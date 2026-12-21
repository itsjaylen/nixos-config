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
  en = cfg.exitNode;

  hasIpv6 = cfg.ipv6Address != null;
  dns = common.splitIpFamilies cfg.dns;
  ifaceSet = lib.concatMapStringsSep ", " (i: ''"${i}"'') en.interfaces;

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
      EXIT_TABLE=${toString common.exitNodeTable}

      ${common.clearPolicyRulesFn 5400 5499}
      clear_policy_rules -4
      clear_policy_rules -6

      ip -4 route replace default via "$NS_IP4" dev "$HOST_VETH" table "$EXIT_TABLE"
      ${
        if hasIpv6 then
          ''ip -6 route replace default via "$NS_IP6" dev "$HOST_VETH" table "$EXIT_TABLE"''
        else
          ''ip -6 route replace blackhole default table "$EXIT_TABLE"''
      }

      # Policy rules at priority 5400-5499 match ONLY forwarded packets arriving on mesh interfaces.
      EXIT_IFACES=(${lib.concatMapStringsSep " " lib.escapeShellArg en.interfaces})
      for iface in "''${EXIT_IFACES[@]}"; do
        ${lib.concatMapStringsSep "\n" (
          d: ''ip -4 rule add pref 5408 iif "$iface" to ${lib.escapeShellArg "${d}/32"} lookup "$EXIT_TABLE"''
        ) dns.v4}
        ${lib.optionalString hasIpv6 (
          lib.concatMapStringsSep "\n" (
            d: ''ip -6 rule add pref 5408 iif "$iface" to ${lib.escapeShellArg "${d}/128"} lookup "$EXIT_TABLE"''
          ) dns.v6
        )}

        ${lib.optionalString en.bypassLan (
          lib.concatMapStringsSep "\n" (
            c: ''ip -4 rule add pref 5410 iif "$iface" to ${lib.escapeShellArg c} lookup main''
          ) common.lanCidrsV4
        )}
        ${lib.optionalString en.bypassLan (
          lib.concatMapStringsSep "\n" (
            c: ''ip -6 rule add pref 5410 iif "$iface" to ${lib.escapeShellArg c} lookup main''
          ) common.lanCidrsV6
        )}

        ip -4 rule add pref 5420 iif "$iface" lookup main suppress_prefixlength 0
        ip -6 rule add pref 5420 iif "$iface" lookup main suppress_prefixlength 0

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
            iifname { ${ifaceSet} } oifname "$HOST_VETH" tcp flags syn tcp option maxseg size set rt mtu
            iifname { ${ifaceSet} } oifname "$HOST_VETH" accept
            ${lib.optionalString en.killswitch ''
              iifname { ${ifaceSet} } oifname { ${ifaceSet} } accept
              ${lib.optionalString en.bypassLan ''
                iifname { ${ifaceSet} } ip daddr { ${lib.concatStringsSep ", " common.lanCidrsV4} } accept
                iifname { ${ifaceSet} } ip6 daddr { ${lib.concatStringsSep ", " common.lanCidrsV6} } accept
              ''}
              iifname { ${ifaceSet} } counter drop
            ''}
          ''}
        }

        chain postrouting {
          type nat hook postrouting priority srcnat; policy accept;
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

      EXIT_TABLE=${toString common.exitNodeTable}

      nft delete table inet airvpn_exit 2>/dev/null || true

      ${common.clearPolicyRulesFn 5400 5499}
      for family in -4 -6; do
        clear_policy_rules "$family"
        ip "$family" route flush table "$EXIT_TABLE" 2>/dev/null || true
      done
    '';
  };
in
{
  options.custom.services.airvpn.exitNode = {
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

  config = lib.mkIf (cfg.enable && en.enable) {
    assertions = [
      {
        assertion = en.interfaces != [ ];
        message = "custom.services.airvpn.exitNode.interfaces must not be empty when exitNode is enabled.";
      }
    ];

    boot.kernel.sysctl = {
      "net.ipv4.ip_forward" = lib.mkDefault 1;
      "net.ipv6.conf.all.forwarding" = lib.mkDefault 1;
    };

    systemd.services.airvpn-exit-node = {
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
  };
}
