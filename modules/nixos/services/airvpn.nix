{
  config,
  lib,
  pkgs,
  host,
  ...
}:
let
  cfg = config.custom.services.airvpn;
  ft = cfg.fullTunnel;
  ns = cfg.confinement;
  en = cfg.exitNode;

  wgFwmark = 51821;
  bypassFwmark = 51822;
  routingTable = 51821;
  exitNodeTable = 51822;

  hasIpv6 = cfg.ipv6Address != null;

  dnsSplit = lib.partition (lib.hasInfix ":") cfg.dns;
  dnsV6 = dnsSplit.right;
  dnsV4 = dnsSplit.wrong;

  bypassCidrSplit = lib.partition (lib.hasInfix ":") ft.bypassCidrs;
  bypassCidrsV6 = bypassCidrSplit.right;
  bypassCidrsV4 = bypassCidrSplit.wrong;

  includeCidrSplit = lib.partition (lib.hasInfix ":") ft.includeCidrs;
  includeCidrsV6 = includeCidrSplit.right;
  includeCidrsV4 = includeCidrSplit.wrong;

  lanCidrsV4 = [
    "10.0.0.0/8"
    "172.16.0.0/12"
    "192.168.0.0/16"
    "100.64.0.0/10" # CGNAT / Tailscale / NetBird
    "169.254.0.0/16"
    "224.0.0.0/4"
    "255.255.255.255/32"
  ];

  lanCidrsV6 = [
    "fe80::/10"
    "fc00::/7"
    "ff00::/8"
  ];

  effectiveBypassV4 = (lib.optionals ft.bypassLan lanCidrsV4) ++ bypassCidrsV4;
  effectiveBypassV6 = (lib.optionals ft.bypassLan lanCidrsV6) ++ bypassCidrsV6;

  effectiveBypassGroups = lib.unique ([ "airvpn-bypass" ] ++ ft.bypassGroups);

  privKeyPath = config.sops.secrets."airvpn_private_key".path;
  pskPath =
    if cfg.presharedKeySecret != null then config.sops.secrets."airvpn_preshared_key".path else "";

  # ---------------------------------------------------------------------------
  # Isolated Network Namespace Lifecycle Scripts
  # ---------------------------------------------------------------------------
  netnsUp = pkgs.writeShellApplication {
    name = "airvpn-netns-up";
    runtimeInputs = with pkgs; [
      bash
      coreutils
      curl
      gawk
      getent
      iproute2
      nftables
      procps
      util-linux
      wireguard-tools
    ];
    text = ''
      set -euo pipefail

      NETNS=${lib.escapeShellArg ns.namespace}
      WG_IFACE=${lib.escapeShellArg cfg.interface}
      HOST_VETH=${lib.escapeShellArg ns.hostVeth}
      NS_VETH=${lib.escapeShellArg ns.nsVeth}
      HOST_IP4=${lib.escapeShellArg ns.hostIp4}
      NS_IP4=${lib.escapeShellArg ns.nsIp4}
      HOST_IP6=${lib.escapeShellArg ns.hostIp6}
      NS_IP6=${lib.escapeShellArg ns.nsIp6}
      ENDPOINT=${lib.escapeShellArg cfg.endpoint}
      SERVER_PUBKEY=${lib.escapeShellArg cfg.serverPublicKey}
      IPV4_ADDR=${lib.escapeShellArg cfg.ipv4Address}
      IPV6_ADDR=${lib.escapeShellArg (if hasIpv6 then cfg.ipv6Address else "")}
      MTU=${toString cfg.mtu}
      KEEPALIVE=${toString cfg.persistentKeepalive}
      LISTEN_PORT=${lib.escapeShellArg (if cfg.listenPort != null then toString cfg.listenPort else "")}
      PRIVKEY_FILE=${lib.escapeShellArg privKeyPath}
      PSK_FILE=${lib.escapeShellArg pskPath}
      WG_FWMARK=${toString wgFwmark}

      # Clean up any stale state from a previous crash/restart
      ip link del "$WG_IFACE" 2>/dev/null || true
      ip link del "$HOST_VETH" 2>/dev/null || true
      ip netns del "$NETNS" 2>/dev/null || true

      # Parse endpoint into host + port (supports host:port, ipv4:port, [ipv6]:port)
      if [[ "$ENDPOINT" =~ ^\[([^\]]+)\]:([0-9]+)$ ]]; then
        EP_HOST="''${BASH_REMATCH[1]}"
        EP_PORT="''${BASH_REMATCH[2]}"
        RESOLVED_ENDPOINT="[$EP_HOST]:$EP_PORT"
      elif [[ "$ENDPOINT" =~ ^([^:]+):([0-9]+)$ ]]; then
        EP_HOST="''${BASH_REMATCH[1]}"
        EP_PORT="''${BASH_REMATCH[2]}"
        if [[ "$EP_HOST" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
          RESOLVED_ENDPOINT="$EP_HOST:$EP_PORT"
        else
          EP_IP=""
          EP_IP6=""
          for _ in 1 2 3 4 5; do
            EP_IP="$(getent ahostsv4 "$EP_HOST" | awk 'NR==1 { print $1 }' || true)"
            [[ -n "$EP_IP" ]] && break
            raw_v6="$(getent ahostsv6 "$EP_HOST" | awk 'NR==1 { print $1 }' || true)"
            if [[ "$raw_v6" =~ ^::ffff:([0-9]+\.[0-9]+\.[0-9]+\.[0-9]+)$ ]]; then
              EP_IP="''${BASH_REMATCH[1]}"
              break
            elif [[ -n "$raw_v6" ]]; then
              EP_IP6="$raw_v6"
              break
            fi
            sleep 2
          done
          if [[ -n "$EP_IP" ]]; then
            RESOLVED_ENDPOINT="$EP_IP:$EP_PORT"
          elif [[ -n "$EP_IP6" ]]; then
            RESOLVED_ENDPOINT="[$EP_IP6]:$EP_PORT"
          else
            echo "airvpn-netns-up: failed to resolve endpoint '$EP_HOST' (network offline?)" >&2
            exit 1
          fi
        fi
      else
        echo "airvpn-netns-up: invalid endpoint format '$ENDPOINT' (expected host:port)" >&2
        exit 1
      fi

      # Write namespace resolv.conf (used by `ip netns exec` and bind-mounted into confined services)
      mkdir -p "/etc/netns/$NETNS"
      chmod 0755 "/etc/netns/$NETNS"
      {
        echo "# Managed by airvpn-netns.service"
        ${lib.concatMapStringsSep "\n" (d: "echo 'nameserver ${d}'") cfg.dns}
      } > "/etc/netns/$NETNS/resolv.conf"
      chmod 0644 "/etc/netns/$NETNS/resolv.conf"

      # Create isolated network namespace
      ip netns add "$NETNS"
      ip -n "$NETNS" link set lo up

      # Create WireGuard interface in the ROOT namespace first, then move it into $NETNS.
      # Per WireGuard's official netns design, the encrypted outer UDP socket stays anchored
      # in the root namespace (using physical WAN) while decrypted traffic lives strictly in $NETNS.
      ip link add "$WG_IFACE" type wireguard
      ip link set "$WG_IFACE" netns "$NETNS"

      # Configure WireGuard inside $NETNS
      wg_args=(
        set "$WG_IFACE"
        fwmark "$WG_FWMARK"
        private-key "$PRIVKEY_FILE"
      )
      if [[ -n "$LISTEN_PORT" ]]; then
        wg_args+=(listen-port "$LISTEN_PORT")
      fi
      wg_args+=(
        peer "$SERVER_PUBKEY"
        endpoint "$RESOLVED_ENDPOINT"
        persistent-keepalive "$KEEPALIVE"
      )
      if [[ -n "$PSK_FILE" ]]; then
        wg_args+=(preshared-key "$PSK_FILE")
      fi
      if [[ -n "$IPV6_ADDR" ]]; then
        wg_args+=(allowed-ips "0.0.0.0/0,::/0")
      else
        wg_args+=(allowed-ips "0.0.0.0/0")
      fi

      ip netns exec "$NETNS" wg "''${wg_args[@]}"

      # Guard against accidentally setting serverPublicKey to the device's own public key
      if [[ -z "$(ip netns exec "$NETNS" wg show "$WG_IFACE" peers)" ]]; then
        echo "airvpn-netns-up: WireGuard peer was not added — check that serverPublicKey is the AirVPN [Peer] PublicKey (not your own device public key)." >&2
        exit 1
      fi

      # Configure WireGuard addresses, MTU, and default routes inside $NETNS
      ip -n "$NETNS" link set "$WG_IFACE" mtu "$MTU"
      ip -n "$NETNS" addr add "$IPV4_ADDR" dev "$WG_IFACE"
      ip -n "$NETNS" link set "$WG_IFACE" up
      ip -n "$NETNS" -4 route replace default dev "$WG_IFACE"

      if [[ -n "$IPV6_ADDR" ]]; then
        ip -n "$NETNS" addr add "$IPV6_ADDR" dev "$WG_IFACE"
        ip -n "$NETNS" -6 route replace default dev "$WG_IFACE"
      else
        ip netns exec "$NETNS" sysctl -qw net.ipv6.conf.all.disable_ipv6=1
        ip netns exec "$NETNS" sysctl -qw net.ipv6.conf.default.disable_ipv6=1
      fi

      # Create veth bridge between host and $NETNS (used for local port proxies and host full-tunnel)
      ip link add "$HOST_VETH" type veth peer name "$NS_VETH"
      ip link set "$HOST_VETH" mtu "$MTU"
      ip link set "$NS_VETH" mtu "$MTU"
      ip link set "$NS_VETH" netns "$NETNS"

      ip addr add "''${HOST_IP4}/30" dev "$HOST_VETH"
      ip link set "$HOST_VETH" up
      ip -n "$NETNS" addr add "''${NS_IP4}/30" dev "$NS_VETH"
      ip -n "$NETNS" link set "$NS_VETH" up

      if [[ -n "$IPV6_ADDR" ]]; then
        ip -6 addr add "''${HOST_IP6}/64" dev "$HOST_VETH" nodad
        ip -n "$NETNS" -6 addr add "''${NS_IP6}/64" dev "$NS_VETH" nodad
      fi

      # Enable forwarding inside $NETNS so host full-tunnel can route through the single WG tunnel
      ip netns exec "$NETNS" sysctl -qw net.ipv4.ip_forward=1
      ip netns exec "$NETNS" sysctl -qw net.ipv4.conf.all.rp_filter=2
      if [[ -n "$IPV6_ADDR" ]]; then
        ip netns exec "$NETNS" sysctl -qw net.ipv6.conf.all.forwarding=1
      fi

      # Apply strict killswitch + NAT firewall inside $NETNS
      ip netns exec "$NETNS" nft -f - <<EOF
      flush ruleset

      table inet airvpn_ns {
        ${lib.optionalString (cfg.inboundForwards != [ ]) ''
        chain prerouting {
          type nat hook prerouting priority dstnat; policy accept;
          ${lib.concatMapStringsSep "\n          " (
            f:
            ''iifname "$WG_IFACE" ${f.protocol} dport ${toString f.from} dnat ip to ''${HOST_IP4}:${toString f.to}''
          ) cfg.inboundForwards}
        }
        ''}

        chain input {
          type filter hook input priority filter; policy drop;
          iifname "lo" accept
          ct state established,related accept
          iifname "$NS_VETH" accept
          ${lib.optionalString (cfg.forwardedPorts != [ ]) ''
            iifname "$WG_IFACE" tcp dport { ${lib.concatMapStringsSep ", " toString cfg.forwardedPorts} } accept
            iifname "$WG_IFACE" udp dport { ${lib.concatMapStringsSep ", " toString cfg.forwardedPorts} } accept
          ''}
        }

        chain forward {
          type filter hook forward priority filter; policy drop;
          ct state established,related accept
          iifname "$NS_VETH" oifname "$WG_IFACE" tcp flags syn tcp option maxseg size set rt mtu
          iifname "$NS_VETH" oifname "$WG_IFACE" accept
          ${lib.concatMapStringsSep "\n          " (
            f:
            ''iifname "$WG_IFACE" oifname "$NS_VETH" ip daddr ''${HOST_IP4}/32 ${f.protocol} dport ${toString f.to} accept''
          ) cfg.inboundForwards}
        }

        chain output {
          type filter hook output priority filter; policy drop;
          oifname "lo" accept
          oifname "$WG_IFACE" accept
          oifname "$NS_VETH" ip daddr ''${HOST_IP4}/32 accept
          ${lib.optionalString hasIpv6 ''
            oifname "$NS_VETH" ip6 daddr ''${HOST_IP6}/128 accept
            oifname "$NS_VETH" meta l4proto icmpv6 accept
          ''}
        }

        chain postrouting {
          type nat hook postrouting priority srcnat; policy accept;
          oifname "$WG_IFACE" masquerade
          ${lib.concatMapStringsSep "\n          " (
            f:
            ''iifname "$WG_IFACE" oifname "$NS_VETH" ip daddr ''${HOST_IP4}/32 ${f.protocol} dport ${toString f.to} masquerade''
          ) cfg.inboundForwards}
        }
      }
      EOF

      # Record the live AirVPN public IPv4 for host services (e.g. Simple Voice Chat)
      # so they don't rely on potentially stale DDNS caches after reconnects.
      mkdir -p /run/airvpn
      chmod 0755 /run/airvpn
      exit_ip4="$(
        ip netns exec "$NETNS" unshare --mount --propagation slave -- bash -c '
          if [[ -d /run/nscd ]]; then
            mount -t tmpfs -o mode=0000,size=1k tmpfs /run/nscd 2>/dev/null || true
          fi
          if [[ -S /run/systemd/resolve/io.systemd.Resolve ]]; then
            mount --bind /dev/null /run/systemd/resolve/io.systemd.Resolve 2>/dev/null || true
          fi
          curl -4 -fsS --max-time 6 https://ifconfig.co/ip 2>/dev/null \
            || curl -4 -fsS --max-time 6 https://ip.me 2>/dev/null \
            || true
        ' | tr -d '[:space:]' || true
      )"
      if [[ "$exit_ip4" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        printf '%s\n' "$exit_ip4" > /run/airvpn/exit-ip4
        chmod 0644 /run/airvpn/exit-ip4
      fi
    '';
  };

  netnsDown = pkgs.writeShellApplication {
    name = "airvpn-netns-down";
    runtimeInputs = with pkgs; [
      coreutils
      iproute2
    ];
    text = ''
      set -euo pipefail
      rm -f /run/airvpn/exit-ip4
      ip link del ${lib.escapeShellArg ns.hostVeth} 2>/dev/null || true
      ip netns del ${lib.escapeShellArg ns.namespace} 2>/dev/null || true
    '';
  };

  # ---------------------------------------------------------------------------
  # Host Full-Tunnel / Split-Tunnel Lifecycle Scripts
  # ---------------------------------------------------------------------------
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
      TABLE=${toString routingTable}
      WG_FWMARK=${toString wgFwmark}
      BYPASS_FWMARK=${toString bypassFwmark}

      clear_rules() {
        local family="$1"
        local pref
        while read -r pref; do
          [[ -n "$pref" ]] && ip "$family" rule del pref "$pref" 2>/dev/null || true
        done < <(ip "$family" rule show | awk -F: '$1 >= 5300 && $1 <= 5399 { print $1 }' | sort -rn)
      }

      clear_rules -4
      clear_rules -6

      # Populate AirVPN routing table on the host (routes via veth into the isolated netns)
      ip -4 route replace default via "$NS_IP4" dev "$HOST_VETH" table "$TABLE"
      ${
        if hasIpv6 then
          ''ip -6 route replace default via "$NS_IP6" dev "$HOST_VETH" table "$TABLE"''
        else
          ''ip -6 route replace blackhole default table "$TABLE"''
      }

      # Policy routing rules sit at priority 5300-5399 (below Tailscale's 5210-5270).
      # 5300: WireGuard outer encrypted UDP socket -> main table (WAN)
      ip -4 rule add pref 5300 fwmark "$WG_FWMARK" lookup main
      ip -6 rule add pref 5300 fwmark "$WG_FWMARK" lookup main

      # 5301: Split-tunnel bypassed apps/users/groups/ports -> main table (WAN)
      ip -4 rule add pref 5301 fwmark "$BYPASS_FWMARK" lookup main
      ip -6 rule add pref 5301 fwmark "$BYPASS_FWMARK" lookup main

      # 5305: Direct veth peer traffic -> main
      ip -4 rule add pref 5305 to "''${NS_IP4}/32" lookup main
      ${lib.optionalString hasIpv6 ''ip -6 rule add pref 5305 to "''${NS_IP6}/128" lookup main''}

      # 5308: AirVPN internal DNS MUST route through the tunnel even though 10.128.0.1 is RFC1918
      ${lib.concatMapStringsSep "\n" (
        d: ''ip -4 rule add pref 5308 to ${lib.escapeShellArg "${d}/32"} lookup "$TABLE"''
      ) dnsV4}
      ${lib.optionalString hasIpv6 (
        lib.concatMapStringsSep "\n" (
          d: ''ip -6 rule add pref 5308 to ${lib.escapeShellArg "${d}/128"} lookup "$TABLE"''
        ) dnsV6
      )}

      # 5310: LAN + explicit bypass CIDRs -> main table
      ${lib.concatMapStringsSep "\n" (
        c: ''ip -4 rule add pref 5310 to ${lib.escapeShellArg c} lookup main''
      ) effectiveBypassV4}
      ${lib.concatMapStringsSep "\n" (
        c: ''ip -6 rule add pref 5310 to ${lib.escapeShellArg c} lookup main''
      ) effectiveBypassV6}

      # 5320: Honor all non-default routes in main (LAN, NetBird wt0, Docker, libvirt, host routes)
      ip -4 rule add pref 5320 lookup main suppress_prefixlength 0
      ip -6 rule add pref 5320 lookup main suppress_prefixlength 0

      # 5350: Route remaining traffic (full mode) or selected includeCidrs (split mode) via AirVPN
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
            ) includeCidrsV4}
            ${lib.concatMapStringsSep "\n" (
              c: ''ip -6 rule add pref 5350 to ${lib.escapeShellArg c} lookup "$TABLE"''
            ) includeCidrsV6}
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

      # Load standalone nftables table `inet airvpn` (does not interfere with nixos-fw/docker/k3s)
      nft delete table inet airvpn 2>/dev/null || true
      nft -f - <<EOF
      table inet airvpn {
        chain route_output {
          type route hook output priority mangle; policy accept;

          # Keep AirVPN DNS and veth bridge traffic un-bypassed so bypassed apps still resolve DNS
          ip daddr ''${NS_IP4}/32 return
          ${lib.optionalString (dnsV4 != [ ]) ''
            ip daddr { ${lib.concatStringsSep ", " dnsV4} } return
          ''}
          ${lib.optionalString hasIpv6 ''
            ip6 daddr ''${NS_IP6}/128 return
            ${lib.optionalString (dnsV6 != [ ]) ''
              ip6 daddr { ${lib.concatStringsSep ", " dnsV6} } return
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
          # Rewrite source IP when a bypassed socket is rerouted from avpn-host onto physical WAN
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

      # Switch host DNS to AirVPN DNS to prevent DNS leaks (restored on airvpn down)
      # With systemd-resolved, per-domain split DNS (e.g. NetBird *.netbird.selfhosted on wt0
      # and Tailscale MagicDNS on tailscale0) continues working while all default queries go to AirVPN.
      ${lib.optionalString (ft.manageDns && ft.routingMode == "full") ''
        if systemctl is-active --quiet systemd-resolved 2>/dev/null; then
          # Disable DefaultRoute on non-VPN physical links so resolved won't leak queries in parallel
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
      TABLE=${toString routingTable}

      # Restore previous DNS configuration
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

      for family in -4 -6; do
        while read -r pref; do
          [[ -n "$pref" ]] && ip "$family" rule del pref "$pref" 2>/dev/null || true
        done < <(ip "$family" rule show | awk -F: '$1 >= 5300 && $1 <= 5399 { print $1 }' | sort -rn)
        ip "$family" route flush table "$TABLE" 2>/dev/null || true
      done
    '';
  };

  # ---------------------------------------------------------------------------
  # Mesh Exit-Node -> AirVPN Routing Scripts (Tailscale / NetBird exit clients)
  # ---------------------------------------------------------------------------
  exitNodeUp = pkgs.writeShellApplication {
    name = "airvpn-exit-node-up";
    runtimeInputs = with pkgs; [
      coreutils
      gawk
      iproute2
      nftables
    ];
    text = ''
      set -euo pipefail

      HOST_VETH=${lib.escapeShellArg ns.hostVeth}
      NS_IP4=${lib.escapeShellArg ns.nsIp4}
      ${lib.optionalString hasIpv6 "NS_IP6=${lib.escapeShellArg ns.nsIp6}"}
      EXIT_TABLE=${toString exitNodeTable}

      clear_exit_rules() {
        local family="$1"
        local pref
        while read -r pref; do
          [[ -n "$pref" ]] && ip "$family" rule del pref "$pref" 2>/dev/null || true
        done < <(ip "$family" rule show | awk -F: '$1 >= 5400 && $1 <= 5499 { print $1 }' | sort -rn)
      }

      clear_exit_rules -4
      clear_exit_rules -6

      # Dedicated routing table for exit-node clients -> AirVPN namespace
      ip -4 route replace default via "$NS_IP4" dev "$HOST_VETH" table "$EXIT_TABLE"
      ${
        if hasIpv6 then
          ''ip -6 route replace default via "$NS_IP6" dev "$HOST_VETH" table "$EXIT_TABLE"''
        else
          ''ip -6 route replace blackhole default table "$EXIT_TABLE"''
      }

      # Policy rules at priority 5400-5499 match ONLY forwarded packets arriving on mesh interfaces.
      # Host's own traffic (SSH, K3s, AdGuard, public ingress) never matches `iif <mesh>` and stays untouched.
      EXIT_IFACES=(${lib.concatMapStringsSep " " lib.escapeShellArg en.interfaces})
      for iface in "''${EXIT_IFACES[@]}"; do
        # 5408: AirVPN internal DNS routes via AirVPN
        ${lib.concatMapStringsSep "\n" (
          d: ''ip -4 rule add pref 5408 iif "$iface" to ${lib.escapeShellArg "${d}/32"} lookup "$EXIT_TABLE"''
        ) dnsV4}
        ${lib.optionalString hasIpv6 (
          lib.concatMapStringsSep "\n" (
            d: ''ip -6 rule add pref 5408 iif "$iface" to ${lib.escapeShellArg "${d}/128"} lookup "$EXIT_TABLE"''
          ) dnsV6
        )}

        # 5410: Optional LAN / RFC1918 / CGNAT bypass so exit clients can still reach local services
        ${lib.optionalString en.bypassLan (
          lib.concatMapStringsSep "\n" (
            c: ''ip -4 rule add pref 5410 iif "$iface" to ${lib.escapeShellArg c} lookup main''
          ) lanCidrsV4
        )}
        ${lib.optionalString en.bypassLan (
          lib.concatMapStringsSep "\n" (
            c: ''ip -6 rule add pref 5410 iif "$iface" to ${lib.escapeShellArg c} lookup main''
          ) lanCidrsV6
        )}

        # 5420: Preserve specific local/mesh routes in main (K3s, NetBird, Docker, LAN)
        ip -4 rule add pref 5420 iif "$iface" lookup main suppress_prefixlength 0
        ip -6 rule add pref 5420 iif "$iface" lookup main suppress_prefixlength 0

        # 5450: Send all remaining internet traffic from exit clients into AirVPN
        ip -4 rule add pref 5450 iif "$iface" lookup "$EXIT_TABLE"
        ip -6 rule add pref 5450 iif "$iface" lookup "$EXIT_TABLE"
      done

      nft delete table inet airvpn_exit 2>/dev/null || true
      nft -f - <<EOF
      table inet airvpn_exit {
        chain forward {
          type filter hook forward priority filter; policy accept;
          ct state established,related accept
          ${lib.optionalString (en.interfaces != [ ]) ''
            iifname { ${lib.concatMapStringsSep ", " (i: ''"${i}"'') en.interfaces} } oifname "$HOST_VETH" tcp flags syn tcp option maxseg size set rt mtu
            iifname { ${lib.concatMapStringsSep ", " (i: ''"${i}"'') en.interfaces} } oifname "$HOST_VETH" accept
            ${lib.optionalString en.killswitch ''
              iifname { ${lib.concatMapStringsSep ", " (i: ''"${i}"'') en.interfaces} } oifname { ${lib.concatMapStringsSep ", " (i: ''"${i}"'') en.interfaces} } accept
              ${lib.optionalString en.bypassLan ''
                iifname { ${lib.concatMapStringsSep ", " (i: ''"${i}"'') en.interfaces} } ip daddr { ${lib.concatStringsSep ", " lanCidrsV4} } accept
                iifname { ${lib.concatMapStringsSep ", " (i: ''"${i}"'') en.interfaces} } ip6 daddr { ${lib.concatStringsSep ", " lanCidrsV6} } accept
              ''}
              iifname { ${lib.concatMapStringsSep ", " (i: ''"${i}"'') en.interfaces} } counter drop
            ''}
          ''}
        }

        chain postrouting {
          type nat hook postrouting priority srcnat; policy accept;
          # Masquerade exit-client source IPs onto avpn-host so the AirVPN namespace routes replies back cleanly
          oifname "$HOST_VETH" masquerade
        }
      }
      EOF
    '';
  };

  exitNodeDown = pkgs.writeShellApplication {
    name = "airvpn-exit-node-down";
    runtimeInputs = with pkgs; [
      coreutils
      gawk
      iproute2
      nftables
    ];
    text = ''
      set -euo pipefail

      EXIT_TABLE=${toString exitNodeTable}

      nft delete table inet airvpn_exit 2>/dev/null || true

      for family in -4 -6; do
        while read -r pref; do
          [[ -n "$pref" ]] && ip "$family" rule del pref "$pref" 2>/dev/null || true
        done < <(ip "$family" rule show | awk -F: '$1 >= 5400 && $1 <= 5499 { print $1 }' | sort -rn)
        ip "$family" route flush table "$EXIT_TABLE" 2>/dev/null || true
      done
    '';
  };

  # ---------------------------------------------------------------------------
  # Privileged-Setup / Immediately-Drop-Privileges Split-Tunnel Helpers
  # ---------------------------------------------------------------------------
  airvpnNetnsExec = pkgs.writeShellScriptBin "airvpn-netns-exec" ''
    set -euo pipefail
    NETNS=${lib.escapeShellArg ns.namespace}

    if [[ ! -e "/var/run/netns/$NETNS" ]]; then
      echo "AirVPN network namespace '$NETNS' is not active. Start it with: sudo systemctl start airvpn-netns" >&2
      exit 1
    fi

    if [[ -z "''${SUDO_UID:-}" || -z "''${SUDO_GID:-}" || -z "''${SUDO_USER:-}" ]]; then
      echo "airvpn-netns-exec must be invoked via sudo (use 'airvpn-run <cmd>')" >&2
      exit 1
    fi

    USER_GROUPS="$(${pkgs.coreutils}/bin/id -G "$SUDO_USER" | ${pkgs.coreutils}/bin/tr ' ' ',')"

    exec ${pkgs.iproute2}/bin/ip netns exec "$NETNS" \
      ${pkgs.util-linux}/bin/unshare --mount --propagation slave -- \
      ${pkgs.bash}/bin/bash -c '
        if [[ -d /run/nscd ]]; then
          '"${pkgs.util-linux}/bin/mount"' -t tmpfs -o mode=0000,size=1k tmpfs /run/nscd 2>/dev/null || true
        fi
        if [[ -S /run/systemd/resolve/io.systemd.Resolve ]]; then
          '"${pkgs.util-linux}/bin/mount"' --bind /dev/null /run/systemd/resolve/io.systemd.Resolve 2>/dev/null || true
        fi
        exec '"${pkgs.util-linux}/bin/setpriv"' \
          --reuid="$1" \
          --regid="$2" \
          --groups="$3" \
          -- "''${@:4}"
      ' _ "$SUDO_UID" "$SUDO_GID" "$USER_GROUPS" "$@"
  '';

  airvpnBypassExec = pkgs.writeShellScriptBin "airvpn-bypass-exec" ''
    set -euo pipefail

    if [[ -z "''${SUDO_UID:-}" || -z "''${SUDO_USER:-}" ]]; then
      echo "airvpn-bypass-exec must be invoked via sudo (use 'airvpn-bypass <cmd>')" >&2
      exit 1
    fi

    BYPASS_GID="$(${pkgs.getent}/bin/getent group airvpn-bypass | ${pkgs.coreutils}/bin/cut -d: -f3)"
    USER_GROUPS="$(${pkgs.coreutils}/bin/id -G "$SUDO_USER" | ${pkgs.coreutils}/bin/tr ' ' ',')"

    exec ${pkgs.util-linux}/bin/setpriv \
      --reuid="$SUDO_UID" \
      --regid="$BYPASS_GID" \
      --groups="$USER_GROUPS" \
      -- "$@"
  '';

  airvpnRun = pkgs.writeShellScriptBin "airvpn-run" ''
    set -euo pipefail
    if [[ $# -eq 0 ]]; then
      echo "Usage: airvpn-run <command> [args...]" >&2
      exit 1
    fi
    if [[ $EUID -eq 0 ]]; then
      exec ${pkgs.iproute2}/bin/ip netns exec ${lib.escapeShellArg ns.namespace} \
        ${pkgs.util-linux}/bin/unshare --mount --propagation slave -- \
        ${pkgs.bash}/bin/bash -c '
          if [[ -d /run/nscd ]]; then
            '"${pkgs.util-linux}/bin/mount"' -t tmpfs -o mode=0000,size=1k tmpfs /run/nscd 2>/dev/null || true
          fi
          if [[ -S /run/systemd/resolve/io.systemd.Resolve ]]; then
            '"${pkgs.util-linux}/bin/mount"' --bind /dev/null /run/systemd/resolve/io.systemd.Resolve 2>/dev/null || true
          fi
          exec "$@"
        ' _ "$@"
    fi
    exec /run/wrappers/bin/sudo -E ${airvpnNetnsExec}/bin/airvpn-netns-exec "$@"
  '';

  airvpnBypass = pkgs.writeShellScriptBin "airvpn-bypass" ''
    set -euo pipefail
    if [[ $# -eq 0 ]]; then
      echo "Usage: airvpn-bypass <command> [args...]" >&2
      exit 1
    fi
    if [[ $EUID -eq 0 ]]; then
      BYPASS_GID="$(${pkgs.getent}/bin/getent group airvpn-bypass | ${pkgs.coreutils}/bin/cut -d: -f3)"
      exec ${pkgs.util-linux}/bin/setpriv --regid="$BYPASS_GID" --keep-groups -- "$@"
    fi
    exec /run/wrappers/bin/sudo -E ${airvpnBypassExec}/bin/airvpn-bypass-exec "$@"
  '';

  airvpnCtl = pkgs.writeShellApplication {
    name = "airvpn";
    runtimeInputs = with pkgs; [
      coreutils
      curl
      iproute2
      systemd
      wireguard-tools
    ];
    text = ''
      set -euo pipefail

      NETNS=${lib.escapeShellArg ns.namespace}
      WG_IFACE=${lib.escapeShellArg cfg.interface}
      FULL_ENABLED=${if ft.enable then "true" else "false"}
      EXIT_ENABLED=${if en.enable then "true" else "false"}

      usage() {
        cat <<'EOF'
      Usage: airvpn <command>

      Commands:
        up                      Enable host-wide AirVPN tunnel (with split-tunneling & killswitch)
        down                    Disable host-wide AirVPN tunnel (isolated netns & confined services stay up)
        toggle                  Toggle host-wide AirVPN tunnel on/off
        exit-node <on|off|toggle> Route Tailscale/NetBird exit-node clients through AirVPN (or home WAN)
        status                  Show tunnel, namespace, exit-node, WireGuard, and confined service status
        check                   Verify public exit IPs (host, isolated netns, and bypass)
        reconnect               Restart AirVPN WireGuard namespace (re-resolves endpoint)
        run <cmd...>            Run a command strictly inside the isolated AirVPN namespace
        bypass <cmd...>         Run a command bypassing the host-wide AirVPN tunnel
      EOF
      }

      cmd="''${1:-status}"
      shift || true

      case "$cmd" in
        up)
          if [[ "$FULL_ENABLED" != "true" ]]; then
            echo "Host full-tunnel is disabled on this host (custom.services.airvpn.fullTunnel.enable = false)." >&2
            exit 1
          fi
          /run/wrappers/bin/sudo ${pkgs.systemd}/bin/systemctl start airvpn-full-tunnel.service
          echo "AirVPN full-tunnel: ON (mode=${ft.routingMode}, killswitch=${lib.boolToString ft.killswitch})"
          ;;
        down)
          if [[ "$FULL_ENABLED" != "true" ]]; then
            echo "Host full-tunnel is disabled on this host." >&2
            exit 1
          fi
          /run/wrappers/bin/sudo ${pkgs.systemd}/bin/systemctl stop airvpn-full-tunnel.service
          echo "AirVPN full-tunnel: OFF (isolated namespace '$NETNS' remains active)"
          ;;
        toggle)
          if [[ "$FULL_ENABLED" != "true" ]]; then
            echo "Host full-tunnel is disabled on this host." >&2
            exit 1
          fi
          if ${pkgs.systemd}/bin/systemctl is-active --quiet airvpn-full-tunnel.service; then
            /run/wrappers/bin/sudo ${pkgs.systemd}/bin/systemctl stop airvpn-full-tunnel.service
            echo "AirVPN full-tunnel: OFF"
          else
            /run/wrappers/bin/sudo ${pkgs.systemd}/bin/systemctl start airvpn-full-tunnel.service
            echo "AirVPN full-tunnel: ON"
          fi
          ;;
        exit-node)
          if [[ "$EXIT_ENABLED" != "true" ]]; then
            echo "Exit-node AirVPN routing is disabled on this host (custom.services.airvpn.exitNode.enable = false)." >&2
            exit 1
          fi
          sub="''${1:-status}"
          case "$sub" in
            on|up|start)
              /run/wrappers/bin/sudo ${pkgs.systemd}/bin/systemctl start airvpn-exit-node.service
              echo "Exit-node routing via AirVPN: ON (interfaces: ${lib.concatStringsSep ", " en.interfaces})"
              ;;
            off|down|stop)
              /run/wrappers/bin/sudo ${pkgs.systemd}/bin/systemctl stop airvpn-exit-node.service
              echo "Exit-node routing via AirVPN: OFF (exit-node clients now use direct host WAN)"
              ;;
            toggle)
              if ${pkgs.systemd}/bin/systemctl is-active --quiet airvpn-exit-node.service; then
                /run/wrappers/bin/sudo ${pkgs.systemd}/bin/systemctl stop airvpn-exit-node.service
                echo "Exit-node routing via AirVPN: OFF (direct host WAN)"
              else
                /run/wrappers/bin/sudo ${pkgs.systemd}/bin/systemctl start airvpn-exit-node.service
                echo "Exit-node routing via AirVPN: ON"
              fi
              ;;
            status)
              en_state="$(${pkgs.systemd}/bin/systemctl is-active airvpn-exit-node.service || true)"
              echo "Exit-node routing via AirVPN: $en_state (interfaces: ${lib.concatStringsSep ", " en.interfaces})"
              ;;
            *)
              echo "Usage: airvpn exit-node <on|off|toggle|status>" >&2
              exit 1
              ;;
          esac
          ;;
        reconnect)
          was_full=0
          was_exit=0
          if [[ "$FULL_ENABLED" == "true" ]] && ${pkgs.systemd}/bin/systemctl is-active --quiet airvpn-full-tunnel.service; then
            was_full=1
          fi
          if [[ "$EXIT_ENABLED" == "true" ]] && ${pkgs.systemd}/bin/systemctl is-active --quiet airvpn-exit-node.service; then
            was_exit=1
          fi
          /run/wrappers/bin/sudo ${pkgs.systemd}/bin/systemctl restart airvpn-netns.service
          if (( was_full == 1 )); then
            /run/wrappers/bin/sudo ${pkgs.systemd}/bin/systemctl start airvpn-full-tunnel.service
          fi
          if (( was_exit == 1 )); then
            /run/wrappers/bin/sudo ${pkgs.systemd}/bin/systemctl start airvpn-exit-node.service
          fi
          echo "AirVPN reconnected."
          ;;
        status)
          ns_state="$(${pkgs.systemd}/bin/systemctl is-active airvpn-netns.service || true)"
          echo "Isolated namespace ($NETNS): $ns_state"
          if [[ "$FULL_ENABLED" == "true" ]]; then
            ft_state="$(${pkgs.systemd}/bin/systemctl is-active airvpn-full-tunnel.service || true)"
            echo "Host full-tunnel:            $ft_state (mode=${ft.routingMode}, killswitch=${lib.boolToString ft.killswitch})"
          else
            echo "Host full-tunnel:            disabled (confinement-only host)"
          fi
          if [[ "$EXIT_ENABLED" == "true" ]]; then
            en_state="$(${pkgs.systemd}/bin/systemctl is-active airvpn-exit-node.service || true)"
            echo "Exit-node via AirVPN:        $en_state (interfaces: ${lib.concatStringsSep ", " en.interfaces}, killswitch=${lib.boolToString en.killswitch})"
          fi
          ${lib.optionalString (ns.services != [ ]) ''
            echo "Confined services:           ${lib.concatStringsSep ", " ns.services}"
          ''}
          ${lib.optionalString (ns.ociContainers != [ ]) ''
            echo "Confined OCI containers:     ${lib.concatStringsSep ", " ns.ociContainers}"
          ''}
          ${lib.optionalString (cfg.forwardedPorts != [ ]) ''
            echo "Forwarded ports:             ${lib.concatMapStringsSep ", " toString cfg.forwardedPorts}"
          ''}
          ${lib.optionalString (cfg.inboundForwards != [ ]) ''
            echo "Inbound host forwards:       ${
              lib.concatMapStringsSep ", " (
                f: "${f.protocol}/${toString f.from}->${ns.hostIp4}:${toString f.to}"
              ) cfg.inboundForwards
            }"
          ''}
          if [[ "$ns_state" == "active" ]]; then
            echo ""
            /run/wrappers/bin/sudo ${pkgs.iproute2}/bin/ip netns exec "$NETNS" ${pkgs.wireguard-tools}/bin/wg show "$WG_IFACE"
          fi
          ;;
        check)
          fetch_ip() {
            local family="$1"
            shift
            "$@" curl "$family" -sS --max-time 6 https://ifconfig.co/ip 2>/dev/null \
              || "$@" curl "$family" -sS --max-time 6 https://ip.me 2>/dev/null \
              || echo "(failed)"
          }
          echo -n "Host IPv4:     "
          fetch_ip -4
          if ${pkgs.systemd}/bin/systemctl is-active --quiet airvpn-netns.service; then
            echo -n "AirVPN IPv4:   "
            fetch_ip -4 ${airvpnRun}/bin/airvpn-run
            ${lib.optionalString hasIpv6 ''
              echo -n "AirVPN IPv6:   "
              fetch_ip -6 ${airvpnRun}/bin/airvpn-run
            ''}
          fi
          if [[ "$FULL_ENABLED" == "true" ]] && ${pkgs.systemd}/bin/systemctl is-active --quiet airvpn-full-tunnel.service; then
            echo -n "Bypass IPv4:   "
            fetch_ip -4 ${airvpnBypass}/bin/airvpn-bypass
          fi
          ;;
        run)
          exec ${airvpnRun}/bin/airvpn-run "$@"
          ;;
        bypass)
          exec ${airvpnBypass}/bin/airvpn-bypass "$@"
          ;;
        -h|--help|help)
          usage
          ;;
        *)
          echo "Unknown command: $cmd" >&2
          usage >&2
          exit 1
          ;;
      esac
    '';
  };

  # ---------------------------------------------------------------------------
  # Local Port Proxies (Host -> Isolated NetNS)
  # ---------------------------------------------------------------------------
  tcpMappings = builtins.filter (m: m.protocol == "tcp") ns.portMappings;
  udpMappings = builtins.filter (m: m.protocol == "udp") ns.portMappings;

  mkTcpProxySocket = m: {
    name = "airvpn-proxy-tcp-${toString m.from}";
    value = {
      description = "AirVPN local TCP proxy socket (${m.listenAddress}:${toString m.from} -> ${ns.namespace}:${toString m.to})";
      wantedBy = [ "sockets.target" ];
      socketConfig = {
        ListenStream = "${m.listenAddress}:${toString m.from}";
        ReusePort = true;
      };
    };
  };

  mkTcpProxyService = m: {
    name = "airvpn-proxy-tcp-${toString m.from}";
    value = {
      description = "AirVPN local TCP proxy (${m.listenAddress}:${toString m.from} -> ${ns.namespace}:${toString m.to})";
      requires = [
        "airvpn-netns.service"
        "airvpn-proxy-tcp-${toString m.from}.socket"
      ];
      after = [
        "airvpn-netns.service"
        "airvpn-proxy-tcp-${toString m.from}.socket"
      ];
      serviceConfig = {
        ExecStart = "${pkgs.systemd}/lib/systemd/systemd-socket-proxyd ${ns.nsIp4}:${toString m.to}";
        PrivateTmp = true;
        PrivateDevices = true;
      };
    };
  };

  mkUdpProxyService = m: {
    name = "airvpn-proxy-udp-${toString m.from}";
    value = {
      description = "AirVPN local UDP proxy (${m.listenAddress}:${toString m.from} -> ${ns.namespace}:${toString m.to})";
      bindsTo = [ "airvpn-netns.service" ];
      after = [ "airvpn-netns.service" ];
      wantedBy = [ "multi-user.target" ];
      serviceConfig = {
        ExecStart = "${pkgs.socat}/bin/socat UDP4-LISTEN:${toString m.from},bind=${m.listenAddress},fork,reuseaddr UDP4:${ns.nsIp4}:${toString m.to}";
        Restart = "on-failure";
        RestartSec = 2;
      };
    };
  };

  # ---------------------------------------------------------------------------
  # Confined Systemd Services & OCI Containers
  # ---------------------------------------------------------------------------
  confinedServiceOverrides = builtins.listToAttrs (
    map (svc: {
      name = svc;
      value = {
        bindsTo = [ "airvpn-netns.service" ];
        after = [ "airvpn-netns.service" ];
        serviceConfig = {
          NetworkNamespacePath = "/var/run/netns/${ns.namespace}";
          BindReadOnlyPaths = [
            "/etc/netns/${ns.namespace}/resolv.conf:/etc/resolv.conf"
          ];
          # Prevent glibc from querying host nscd or systemd-resolved sockets (blocks DNS leaks
          # without hiding /run/systemd/resolve/stub-resolv.conf which /etc/resolv.conf symlinks to)
          InaccessiblePaths = [
            "-/run/nscd"
            "-/run/systemd/resolve/io.systemd.Resolve"
          ];
        };
      };
    }) ns.services
  );

  ociBackend = config.virtualisation.oci-containers.backend;

  confinedOciContainerOverrides = builtins.listToAttrs (
    map (name: {
      inherit name;
      value = {
        extraOptions = [
          "--network=ns:/var/run/netns/${ns.namespace}"
        ]
        ++ map (d: "--dns=${d}") cfg.dns;
      };
    }) ns.ociContainers
  );

  confinedOciServiceOverrides = builtins.listToAttrs (
    map (name: {
      name = "${ociBackend}-${name}";
      value = {
        bindsTo = [ "airvpn-netns.service" ];
        after = [ "airvpn-netns.service" ];
      };
    }) ns.ociContainers
  );
in
{
  options.custom.services.airvpn = {
    enable = lib.mkEnableOption "AirVPN WireGuard client with isolated namespace confinement and toggleable split-tunnel full VPN";

    interface = lib.mkOption {
      type = lib.types.str;
      default = "wg-airvpn";
      description = "WireGuard interface name (created inside the isolated network namespace).";
    };

    endpoint = lib.mkOption {
      type = lib.types.str;
      default = "us3.vpn.airdns.org:1637";
      example = "america3.vpn.airdns.org:1637";
      description = "AirVPN WireGuard server endpoint (host:port or ip:port).";
    };

    serverPublicKey = lib.mkOption {
      type = lib.types.str;
      default = "";
      description = "AirVPN WireGuard server PublicKey from the AirVPN Config Generator.";
    };

    ipv4Address = lib.mkOption {
      type = lib.types.str;
      default = "";
      example = "10.128.0.2/32";
      description = "Device IPv4 Address (with CIDR) assigned by AirVPN for this host's keypair.";
    };

    ipv6Address = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "fd7d:76ee:e68f:a993::1234/128";
      description = "Optional device IPv6 Address (with CIDR) assigned by AirVPN. When null, IPv6 is disabled inside the namespace and blackholed during full-tunnel mode.";
    };

    dns = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ "10.128.0.1" ];
      example = [
        "10.128.0.1"
        "fd7d:76ee:e68f:a993::1"
      ];
      description = "DNS servers used inside the AirVPN namespace and on the host when fullTunnel.manageDns is enabled.";
    };

    mtu = lib.mkOption {
      type = lib.types.ints.between 1280 1500;
      default = 1320;
      description = "MTU for the WireGuard interface and veth link (AirVPN recommends 1320).";
    };

    persistentKeepalive = lib.mkOption {
      type = lib.types.ints.unsigned;
      default = 15;
      description = "WireGuard PersistentKeepalive interval in seconds.";
    };

    listenPort = lib.mkOption {
      type = lib.types.nullOr lib.types.port;
      default = null;
      description = "Optional fixed local UDP listen port for WireGuard (null uses an ephemeral port, avoiding conflicts with NetBird on 51820).";
    };

    sopsFile = lib.mkOption {
      type = lib.types.path;
      default =
        if config.custom.profiles.workstation.enable then
          ../../../secrets/workstation.yaml
        else
          ../../../secrets/server/airvpn.yaml;
      description = "SOPS-encrypted YAML file holding this host's AirVPN WireGuard keys.";
    };

    privateKeySecret = lib.mkOption {
      type = lib.types.str;
      default = "airvpn/${host}/private_key";
      description = "Key path inside sopsFile for the AirVPN WireGuard PrivateKey.";
    };

    presharedKeySecret = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = "airvpn/${host}/preshared_key";
      description = "Optional key path inside sopsFile for the AirVPN WireGuard PresharedKey (null to omit).";
    };

    forwardedPorts = lib.mkOption {
      type = lib.types.listOf lib.types.port;
      default = [ ];
      example = [ 25123 ];
      description = "AirVPN forwarded ports (TCP and UDP) allowed inbound from the WireGuard interface into the isolated namespace.";
    };

    inboundForwards = lib.mkOption {
      type = lib.types.listOf (
        lib.types.submodule (
          { config, ... }:
          {
            options = {
              from = lib.mkOption {
                type = lib.types.port;
                description = "Public AirVPN forwarded port arriving on the WireGuard interface.";
              };
              to = lib.mkOption {
                type = lib.types.port;
                default = config.from;
                description = "Target port on the host (reached via `confinement.hostIp4`).";
              };
              protocol = lib.mkOption {
                type = lib.types.enum [
                  "tcp"
                  "udp"
                ];
                default = "udp";
                description = "Transport protocol to forward from AirVPN to the host.";
              };
            };
          }
        )
      );
      default = [ ];
      example = [
        {
          from = 16187;
          to = 24454;
          protocol = "udp";
        }
      ];
      description = "Forward inbound AirVPN ports from WireGuard directly to host services over the veth bridge via kernel nftables DNAT+SNAT without exposing the port on the host WAN/LAN.";
    };

    confinement = {
      namespace = lib.mkOption {
        type = lib.types.str;
        default = "airvpn";
        description = "Name of the isolated Linux network namespace.";
      };

      hostVeth = lib.mkOption {
        type = lib.types.str;
        default = "avpn-host";
        description = "Host-side veth interface name bridging to the AirVPN namespace.";
      };

      nsVeth = lib.mkOption {
        type = lib.types.str;
        default = "avpn-vpn";
        description = "Namespace-side veth interface name.";
      };

      hostIp4 = lib.mkOption {
        type = lib.types.str;
        default = "10.200.200.1";
        description = "Host-side IPv4 address on the /30 veth link.";
      };

      nsIp4 = lib.mkOption {
        type = lib.types.str;
        default = "10.200.200.2";
        description = "Namespace-side IPv4 address on the /30 veth link.";
      };

      hostIp6 = lib.mkOption {
        type = lib.types.str;
        default = "fd00:a17:b00::1";
        description = "Host-side IPv6 ULA address on the /64 veth link (active when ipv6Address is set).";
      };

      nsIp6 = lib.mkOption {
        type = lib.types.str;
        default = "fd00:a17:b00::2";
        description = "Namespace-side IPv6 ULA address on the /64 veth link (active when ipv6Address is set).";
      };

      services = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        example = [ "qbittorrent" ];
        description = "Systemd service names (without .service) strictly confined inside the AirVPN namespace with leakproof DNS.";
      };

      ociContainers = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        example = [ "my-public-service" ];
        description = "virtualisation.oci-containers.containers names confined strictly inside the AirVPN namespace. Do not set container `ports` on confined containers; use `confinement.portMappings` for local access and `forwardedPorts` for public access via AirVPN.";
      };

      portMappings = lib.mkOption {
        type = lib.types.listOf (
          lib.types.submodule (
            { config, ... }:
            {
              options = {
                from = lib.mkOption {
                  type = lib.types.port;
                  description = "Host port to listen on.";
                };
                to = lib.mkOption {
                  type = lib.types.port;
                  default = config.from;
                  description = "Target port inside the AirVPN namespace (defaults to `from`).";
                };
                listenAddress = lib.mkOption {
                  type = lib.types.str;
                  default = "127.0.0.1";
                  description = "Host address to bind (127.0.0.1 for local-only, 0.0.0.0 for LAN).";
                };
                protocol = lib.mkOption {
                  type = lib.types.enum [
                    "tcp"
                    "udp"
                  ];
                  default = "tcp";
                  description = "Transport protocol to proxy.";
                };
                openFirewall = lib.mkOption {
                  type = lib.types.bool;
                  default = false;
                  description = "Open the host port in networking.firewall.";
                };
              };
            }
          )
        );
        default = [ ];
        description = "Local host-to-namespace port proxies for reaching confined services (e.g. WebUIs) from localhost or LAN.";
      };
    };

    fullTunnel = {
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

    exitNode = {
      enable = lib.mkEnableOption "Allow routing mesh VPN exit-node traffic (Tailscale/NetBird) through AirVPN without affecting host traffic";

      autoStart = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Automatically route exit-node client traffic through AirVPN at boot (when false, clients exit via direct host WAN until toggled with `airvpn exit-node on`).";
      };

      interfaces = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [
          "tailscale0"
          "wt0"
        ];
        description = "Mesh VPN interfaces whose forwarded exit-node traffic routes through AirVPN when active.";
      };

      bypassLan = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Allow exit-node clients to reach local LAN/RFC1918/CGNAT subnets directly instead of routing them into AirVPN.";
      };

      killswitch = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "When exit-node AirVPN routing is active, drop non-LAN forwarded traffic from exit-node interfaces that attempts to leave via physical WAN.";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = cfg.serverPublicKey != "";
        message = "custom.services.airvpn.serverPublicKey must be set (copy PublicKey from your AirVPN WireGuard config).";
      }
      {
        assertion = cfg.ipv4Address != "";
        message = "custom.services.airvpn.ipv4Address must be set (copy IPv4 Address from your AirVPN WireGuard config, e.g. 10.x.x.x/32).";
      }
      {
        assertion = cfg.dns != [ ];
        message = "custom.services.airvpn.dns must contain at least one DNS server (e.g. [ \"10.128.0.1\" ]).";
      }
      {
        assertion = !en.enable || en.interfaces != [ ];
        message = "custom.services.airvpn.exitNode.interfaces must not be empty when exitNode is enabled.";
      }
    ];

    sops.secrets = {
      "airvpn_private_key" = {
        sopsFile = cfg.sopsFile;
        key = cfg.privateKeySecret;
        owner = "root";
        mode = "0400";
      };
    }
    // lib.optionalAttrs (cfg.presharedKeySecret != null) {
      "airvpn_preshared_key" = {
        sopsFile = cfg.sopsFile;
        key = cfg.presharedKeySecret;
        owner = "root";
        mode = "0400";
      };
    };

    boot.kernel.sysctl = lib.mkIf en.enable {
      "net.ipv4.ip_forward" = lib.mkDefault 1;
      "net.ipv6.conf.all.forwarding" = lib.mkDefault 1;
    };

    # Enable systemd-resolved on full-tunnel hosts so per-domain split DNS
    # (e.g. NetBird *.netbird.selfhosted on wt0, Tailscale MagicDNS on tailscale0)
    # continues working while all default queries route exclusively through AirVPN DNS.
    services.resolved.enable = lib.mkIf (ft.enable && ft.manageDns) (lib.mkDefault true);

    # Group used by `airvpn-bypass` / `airvpn bypass` for per-app split tunneling
    users.groups.airvpn-bypass = { };

    environment.systemPackages = with pkgs; [
      wireguard-tools
      airvpnCtl
      airvpnRun
      airvpnBypass
    ];

    networking = {
      # Keep NetworkManager from touching our WireGuard or veth bridge interfaces
      networkmanager = {
        unmanaged = [
          "interface-name:${cfg.interface}"
          "interface-name:${ns.hostVeth}"
        ];

        # Re-attempt bringing up airvpn-netns when Wi-Fi/Ethernet connects (helpful on laptops booting offline)
        dispatcherScripts = [
          {
            source = pkgs.writeText "90-airvpn-netns" ''
              #!/bin/sh
              if [ "$2" = "up" ]; then
                case "$1" in
                  ${ns.hostVeth}|${cfg.interface}|lo|tailscale0|wt0|docker*|veth*|virbr*|br-*)
                    exit 0
                    ;;
                esac
                if ! ${pkgs.systemd}/bin/systemctl is-active --quiet airvpn-netns.service; then
                  ${pkgs.systemd}/bin/systemctl start --no-block airvpn-netns.service
                fi
              fi
            '';
            type = "basic";
          }
        ];
      };

      firewall = {
        # Loose reverse-path filtering is required for policy-routed WireGuard split tunneling
        checkReversePath = lib.mkDefault "loose";
        trustedInterfaces = [ ns.hostVeth ];
        allowedTCPPorts = map (m: m.from) (builtins.filter (m: m.openFirewall) tcpMappings);
        allowedUDPPorts = map (m: m.from) (builtins.filter (m: m.openFirewall) udpMappings);
      };
    };

    # Passwordless sudo for wheel to toggle AirVPN and run privilege-dropping split-tunnel helpers
    security.sudo.extraRules = [
      {
        groups = [ "wheel" ];
        commands = [
          {
            command = "${airvpnNetnsExec}/bin/airvpn-netns-exec";
            options = [
              "NOPASSWD"
              "SETENV"
            ];
          }
          {
            command = "${airvpnBypassExec}/bin/airvpn-bypass-exec";
            options = [
              "NOPASSWD"
              "SETENV"
            ];
          }
          {
            command = "${pkgs.systemd}/bin/systemctl start airvpn-full-tunnel.service";
            options = [ "NOPASSWD" ];
          }
          {
            command = "${pkgs.systemd}/bin/systemctl stop airvpn-full-tunnel.service";
            options = [ "NOPASSWD" ];
          }
          {
            command = "${pkgs.systemd}/bin/systemctl restart airvpn-full-tunnel.service";
            options = [ "NOPASSWD" ];
          }
          {
            command = "${pkgs.systemd}/bin/systemctl start airvpn-netns.service";
            options = [ "NOPASSWD" ];
          }
          {
            command = "${pkgs.systemd}/bin/systemctl stop airvpn-netns.service";
            options = [ "NOPASSWD" ];
          }
          {
            command = "${pkgs.systemd}/bin/systemctl restart airvpn-netns.service";
            options = [ "NOPASSWD" ];
          }
          {
            command = "${pkgs.systemd}/bin/systemctl start airvpn-exit-node.service";
            options = [ "NOPASSWD" ];
          }
          {
            command = "${pkgs.systemd}/bin/systemctl stop airvpn-exit-node.service";
            options = [ "NOPASSWD" ];
          }
          {
            command = "${pkgs.systemd}/bin/systemctl restart airvpn-exit-node.service";
            options = [ "NOPASSWD" ];
          }
          {
            command = "${pkgs.iproute2}/bin/ip netns exec ${ns.namespace} ${pkgs.wireguard-tools}/bin/wg show ${cfg.interface}";
            options = [ "NOPASSWD" ];
          }
        ];
      }
    ];

    virtualisation.oci-containers.containers = confinedOciContainerOverrides;

    systemd = {
      tmpfiles.rules = [
        "d /etc/netns/${ns.namespace} 0755 root root -"
      ];

      sockets = builtins.listToAttrs (map mkTcpProxySocket tcpMappings);

      services = lib.mkMerge [
        {
          airvpn-netns = {
            description = "AirVPN WireGuard isolated network namespace (${ns.namespace})";
            wantedBy = [ "multi-user.target" ];
            after = [ "network-online.target" ];
            wants = [ "network-online.target" ];
            restartTriggers = [ netnsUp ];
            serviceConfig = {
              Type = "oneshot";
              RemainAfterExit = true;
              ExecStart = "${netnsUp}/bin/airvpn-netns-up";
              ExecStop = "${netnsDown}/bin/airvpn-netns-down";
            };
          };
        }
        (lib.mkIf ft.enable {
          airvpn-full-tunnel = {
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
        })
        (lib.mkIf en.enable {
          airvpn-exit-node = {
            description = "Route mesh VPN exit-node traffic (${lib.concatStringsSep ", " en.interfaces}) through AirVPN";
            bindsTo = [ "airvpn-netns.service" ];
            after = [ "airvpn-netns.service" ];
            wantedBy = lib.optionals en.autoStart [ "multi-user.target" ];
            restartTriggers = [ exitNodeUp ];
            serviceConfig = {
              Type = "oneshot";
              RemainAfterExit = true;
              ExecStart = "${exitNodeUp}/bin/airvpn-exit-node-up";
              ExecStop = "${exitNodeDown}/bin/airvpn-exit-node-down";
            };
          };
        })
        (builtins.listToAttrs (map mkTcpProxyService tcpMappings))
        (builtins.listToAttrs (map mkUdpProxyService udpMappings))
        confinedServiceOverrides
        confinedOciServiceOverrides
      ];
    };
  };
}
