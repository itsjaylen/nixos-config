{
  config,
  lib,
  pkgs,
  ...
}:
let
  common = import ./common.nix { inherit lib pkgs; };
  cfg = config.custom.services.airvpn;
  ns = cfg.confinement;
  ft = cfg.fullTunnel;

  hasIpv6 = cfg.ipv6Address != null;
  dns = common.splitIpFamilies cfg.dns;
  bypassCidrs = common.splitIpFamilies ft.bypassCidrs;
  includeCidrs = common.splitIpFamilies ft.includeCidrs;

  effectiveBypassV4 = (lib.optionals ft.bypassLan common.lanCidrsV4) ++ bypassCidrs.v4;
  effectiveBypassV6 = (lib.optionals ft.bypassLan common.lanCidrsV6) ++ bypassCidrs.v6;
  effectiveBypassGroups = lib.unique ([ "airvpn-bypass" ] ++ ft.bypassGroups);

  fullTunnelUp = pkgs.writeShellApplication {
    name = "airvpn-full-tunnel-up";
    runtimeInputs = with pkgs; [
      coreutils
      gawk
      getent
      gnugrep
      iproute2
      nftables
      openresolv
      systemd
    ];
    text = ''
      set -euo pipefail

      HOST_VETH=${lib.escapeShellArg ns.hostVeth}
      NS_IP4=${lib.escapeShellArg ns.nsIp4}
      ${lib.optionalString hasIpv6 "NS_IP6=${lib.escapeShellArg ns.nsIp6}"}
      TABLE=${toString common.routingTable}
      WG_FWMARK=${toString common.wgFwmark}
      BYPASS_FWMARK=${toString common.bypassFwmark}

      ${common.clearPolicyRulesFn 5300 5399}
      clear_policy_rules -4
      clear_policy_rules -6

      # Route via veth into the isolated AirVPN namespace
      ip -4 route replace default via "$NS_IP4" dev "$HOST_VETH" table "$TABLE"
      ${
        if hasIpv6 then
          ''ip -6 route replace default via "$NS_IP6" dev "$HOST_VETH" table "$TABLE"''
        else
          ''ip -6 route replace blackhole default table "$TABLE"''
      }

      # Policy rules at priority 5300-5399 (below Tailscale's 5210-5270)
      ip -4 rule add pref 5300 fwmark "$WG_FWMARK" lookup main
      ip -6 rule add pref 5300 fwmark "$WG_FWMARK" lookup main

      ip -4 rule add pref 5301 fwmark "$BYPASS_FWMARK" lookup main
      ip -6 rule add pref 5301 fwmark "$BYPASS_FWMARK" lookup main

      ip -4 rule add pref 5305 to "''${NS_IP4}/32" lookup main
      ${lib.optionalString hasIpv6 ''ip -6 rule add pref 5305 to "''${NS_IP6}/128" lookup main''}

      # AirVPN DNS MUST route through the tunnel even though 10.128.0.1 is RFC1918
      ${lib.concatMapStringsSep "\n" (
        d: ''ip -4 rule add pref 5308 to ${lib.escapeShellArg "${d}/32"} lookup "$TABLE"''
      ) dns.v4}
      ${lib.optionalString hasIpv6 (
        lib.concatMapStringsSep "\n" (
          d: ''ip -6 rule add pref 5308 to ${lib.escapeShellArg "${d}/128"} lookup "$TABLE"''
        ) dns.v6
      )}

      # LAN + explicit bypass CIDRs -> main table
      ${lib.concatMapStringsSep "\n" (
        c: ''ip -4 rule add pref 5310 to ${lib.escapeShellArg c} lookup main''
      ) effectiveBypassV4}
      ${lib.concatMapStringsSep "\n" (
        c: ''ip -6 rule add pref 5310 to ${lib.escapeShellArg c} lookup main''
      ) effectiveBypassV6}

      # Honor all non-default routes in main (LAN, NetBird wt0, Docker, libvirt, host routes)
      ip -4 rule add pref 5320 lookup main suppress_prefixlength 0
      ip -6 rule add pref 5320 lookup main suppress_prefixlength 0

      # Route remaining traffic (full mode) or selected includeCidrs (split mode) via AirVPN
      ${
        if ft.routingMode == "full" then
          ''
            ip -4 rule add pref 5350 lookup "$TABLE"
            ip -6 rule add pref 5350 lookup "$TABLE"
          ''
        else
          ''
            ${lib.concatMapStringsSep "\n" (
              c: ''ip -4 rule add pref 5350 to ${lib.escapeShellArg c} lookup "$TABLE"''
            ) includeCidrs.v4}
            ${lib.concatMapStringsSep "\n" (
              c: ''ip -6 rule add pref 5350 to ${lib.escapeShellArg c} lookup "$TABLE"''
            ) includeCidrs.v6}
          ''
      }

      # Resolve bypass group GIDs and user UIDs to integers for nftables
      BYPASS_GROUP_NAMES=(${lib.concatMapStringsSep " " lib.escapeShellArg effectiveBypassGroups})
      BYPASS_GIDS=()
      for grp in "''${BYPASS_GROUP_NAMES[@]}"; do
        gid="$(getent group "$grp" | cut -d: -f3 || true)"
        [[ -n "$gid" ]] && BYPASS_GIDS+=("$gid")
      done

      BYPASS_USER_NAMES=(${lib.concatMapStringsSep " " lib.escapeShellArg ft.bypassUsers})
      BYPASS_UIDS=()
      for usr in "''${BYPASS_USER_NAMES[@]}"; do
        uid="$(id -u "$usr" 2>/dev/null || true)"
        [[ -n "$uid" ]] && BYPASS_UIDS+=("$uid")
      done

      GID_RULES=""
      if (( ''${#BYPASS_GIDS[@]} > 0 )); then
        GID_CSV="$(IFS=,; echo "''${BYPASS_GIDS[*]}")"
        GID_RULES="meta skgid { $GID_CSV } meta mark set $BYPASS_FWMARK"
      fi

      UID_RULES=""
      if (( ''${#BYPASS_UIDS[@]} > 0 )); then
        UID_CSV="$(IFS=,; echo "''${BYPASS_UIDS[*]}")"
        UID_RULES="meta skuid { $UID_CSV } meta mark set $BYPASS_FWMARK"
      fi

      nft delete table inet airvpn 2>/dev/null || true
      nft -f - <<EOF
      table inet airvpn {
        chain route_output {
          type route hook output priority mangle; policy accept;

          # Keep AirVPN DNS and veth bridge un-bypassed so bypassed apps still resolve DNS
          ip daddr ''${NS_IP4}/32 return
          ${lib.optionalString (dns.v4 != [ ]) ''
            ip daddr { ${lib.concatStringsSep ", " dns.v4} } return
          ''}
          ${lib.optionalString hasIpv6 ''
            ip6 daddr ''${NS_IP6}/128 return
            ${lib.optionalString (dns.v6 != [ ]) ''
              ip6 daddr { ${lib.concatStringsSep ", " dns.v6} } return
            ''}
          ''}

          $GID_RULES
          $UID_RULES
          ${lib.optionalString (ft.bypassTcpPorts != [ ]) ''
            tcp dport { ${lib.concatMapStringsSep ", " toString ft.bypassTcpPorts} } meta mark set $BYPASS_FWMARK
          ''}
          ${lib.optionalString (ft.bypassUdpPorts != [ ]) ''
            udp dport { ${lib.concatMapStringsSep ", " toString ft.bypassUdpPorts} } meta mark set $BYPASS_FWMARK
          ''}
        }

        chain nat_postrouting {
          type nat hook postrouting priority srcnat; policy accept;
          meta mark $BYPASS_FWMARK oifname != "lo" masquerade
        }

        ${lib.optionalString (ft.routingMode == "full" && ft.killswitch) ''
          chain killswitch_output {
            type filter hook output priority filter; policy accept;

            oifname { ${
              lib.concatMapStringsSep ", " (i: ''"${i}"'') (
                lib.unique (
                  [
                    "lo"
                    ns.hostVeth
                  ]
                  ++ ft.bypassInterfaces
                )
              )
            } } accept
            meta mark { $WG_FWMARK, $BYPASS_FWMARK } accept

            # Allow DHCP & IPv6 neighbor discovery on physical interfaces
            udp sport 68 udp dport 67 accept
            udp sport 546 udp dport 547 accept
            meta l4proto icmpv6 accept

            ${lib.optionalString (effectiveBypassV4 != [ ]) ''
              ip daddr { ${lib.concatStringsSep ", " effectiveBypassV4} } accept
            ''}
            ${lib.optionalString (effectiveBypassV6 != [ ]) ''
              ip6 daddr { ${lib.concatStringsSep ", " effectiveBypassV6} } accept
            ''}

            counter drop
          }
        ''}
      }
      EOF

      # Switch host DNS to AirVPN DNS while full-tunnel is active (restored on down)
      ${lib.optionalString (ft.manageDns && ft.routingMode == "full") ''
        if systemctl is-active --quiet systemd-resolved 2>/dev/null; then
          rm -f /run/airvpn-resolved-links
          while read -r iface; do
            case "$iface" in
              ""|"$HOST_VETH"|lo|wt0|tailscale0) continue ;;
            esac
            if resolvectl default-route "$iface" 2>/dev/null | grep -qi ': yes'; then
              echo "$iface" >> /run/airvpn-resolved-links
              resolvectl default-route "$iface" false 2>/dev/null || true
            fi
          done < <(ip -o link show | awk -F': ' '{ split($2, a, "@"); print a[1] }')

          resolvectl dns "$HOST_VETH" ${lib.concatMapStringsSep " " lib.escapeShellArg cfg.dns}
          resolvectl domain "$HOST_VETH" "~."
          resolvectl default-route "$HOST_VETH" true
        else
          {
            ${lib.concatMapStringsSep "\n" (d: "echo 'nameserver ${d}'") cfg.dns}
          } | resolvconf -a "$HOST_VETH" -m 0 -x
        fi
      ''}
    '';
  };

  fullTunnelDown = pkgs.writeShellApplication {
    name = "airvpn-full-tunnel-down";
    runtimeInputs = with pkgs; [
      coreutils
      gawk
      iproute2
      nftables
      openresolv
      systemd
    ];
    text = ''
      set -euo pipefail

      HOST_VETH=${lib.escapeShellArg ns.hostVeth}
      TABLE=${toString common.routingTable}

      ${lib.optionalString ft.manageDns ''
        if systemctl is-active --quiet systemd-resolved 2>/dev/null; then
          resolvectl revert "$HOST_VETH" 2>/dev/null || true
          if [[ -f /run/airvpn-resolved-links ]]; then
            while read -r iface; do
              [[ -n "$iface" ]] && resolvectl default-route "$iface" true 2>/dev/null || true
            done < /run/airvpn-resolved-links
            rm -f /run/airvpn-resolved-links
          fi
        else
          resolvconf -d "$HOST_VETH" 2>/dev/null || true
        fi
      ''}

      nft delete table inet airvpn 2>/dev/null || true

      ${common.clearPolicyRulesFn 5300 5399}
      for family in -4 -6; do
        clear_policy_rules "$family"
        ip "$family" route flush table "$TABLE" 2>/dev/null || true
      done
    '';
  };
in
{
  options.custom.services.airvpn.fullTunnel = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = config.custom.profiles.workstation.enable;
      description = "Enable toggleable host-wide AirVPN routing (`airvpn up/down/toggle`) with split tunneling and killswitch. Disabled by default on servers.";
    };

    autoStart = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Automatically activate the host-wide tunnel at boot (when false, toggle on-demand via `airvpn up`).";
    };

    routingMode = lib.mkOption {
      type = lib.types.enum [
        "full"
        "split"
      ];
      default = "full";
      description = ''
        Host routing behavior when `airvpn up` is active:
        - "full": Route all host traffic through AirVPN except LAN, mesh VPNs, bypassCidrs, bypassUsers/Groups, and `airvpn bypass` processes.
        - "split": Route only `includeCidrs` (plus confined services and `airvpn run`) through AirVPN while keeping normal host traffic on WAN.
      '';
    };

    killswitch = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "In full-tunnel mode, drop non-bypassed outbound packets attempting to leave via non-VPN interfaces.";
    };

    manageDns = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Switch host DNS to AirVPN DNS while full-tunnel is active (set false to keep local AdGuard/LAN DNS).";
    };

    bypassLan = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Always bypass AirVPN for private RFC1918 LAN, link-local, CGNAT (Tailscale/NetBird), and ULA subnets.";
    };

    bypassCidrs = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [ "203.0.113.0/24" ];
      description = "IPv4 or IPv6 CIDRs that always bypass AirVPN in full-tunnel mode.";
    };

    includeCidrs = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [ "198.51.100.0/24" ];
      description = "IPv4 or IPv6 CIDRs routed through AirVPN when routingMode = \"split\".";
    };

    bypassInterfaces = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [
        "lo"
        "tailscale0"
        "wt0"
        "docker0"
        "virbr0"
        "cni0"
        "flannel.1"
      ];
      description = "Interfaces permitted through the host killswitch in full-tunnel mode.";
    };

    bypassUsers = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [ "syncthing" ];
      description = "System usernames whose traffic always bypasses AirVPN in full-tunnel mode.";
    };

    bypassGroups = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Additional system group names whose primary-GID traffic always bypasses AirVPN (`airvpn-bypass` is always included).";
    };

    bypassTcpPorts = lib.mkOption {
      type = lib.types.listOf lib.types.port;
      default = [ ];
      description = "Destination TCP ports that always bypass AirVPN in full-tunnel mode.";
    };

    bypassUdpPorts = lib.mkOption {
      type = lib.types.listOf lib.types.port;
      default = [ ];
      description = "Destination UDP ports that always bypass AirVPN in full-tunnel mode.";
    };
  };

  config = lib.mkIf (cfg.enable && ft.enable) {
    # Enable systemd-resolved so per-domain split DNS (NetBird, Tailscale) keeps working
    # while default queries route exclusively through AirVPN DNS.
    services.resolved.enable = lib.mkIf ft.manageDns (lib.mkDefault true);

    systemd.services.airvpn-full-tunnel = {
      description = "AirVPN host-wide tunnel and split-tunnel routing";
      bindsTo = [ "airvpn-netns.service" ];
      after = [ "airvpn-netns.service" ];
      wantedBy = lib.optionals ft.autoStart [ "multi-user.target" ];
      restartTriggers = [ fullTunnelUp ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = "${fullTunnelUp}/bin/airvpn-full-tunnel-up";
        ExecStop = "${fullTunnelDown}/bin/airvpn-full-tunnel-down";
      };
    };
  };
}
