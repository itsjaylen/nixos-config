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
  resolved = common.collectConfinements config;

  hasIpv6 = cfg.ipv6Address != null;
  privKeyPath = config.sops.secrets."airvpn_private_key".path;
  pskPath =
    if cfg.presharedKeySecret != null then config.sops.secrets."airvpn_preshared_key".path else "";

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
      WG_FWMARK=${toString common.wgFwmark}

      resolve_endpoint() {
        local ep="$1" host port ip4 raw_v6
        if [[ "$ep" =~ ^\[([^\]]+)\]:([0-9]+)$ ]]; then
          printf '[%s]:%s\n' "''${BASH_REMATCH[1]}" "''${BASH_REMATCH[2]}"
          return 0
        fi
        if [[ ! "$ep" =~ ^([^:]+):([0-9]+)$ ]]; then
          echo "airvpn-netns-up: invalid endpoint format '$ep' (expected host:port)" >&2
          return 1
        fi
        host="''${BASH_REMATCH[1]}"
        port="''${BASH_REMATCH[2]}"
        if [[ "$host" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
          printf '%s:%s\n' "$host" "$port"
          return 0
        fi
        for _ in 1 2 3 4 5; do
          ip4="$(getent ahostsv4 "$host" | awk 'NR==1 { print $1 }' || true)"
          if [[ -n "$ip4" ]]; then
            printf '%s:%s\n' "$ip4" "$port"
            return 0
          fi
          raw_v6="$(getent ahostsv6 "$host" | awk 'NR==1 { print $1 }' || true)"
          if [[ "$raw_v6" =~ ^::ffff:([0-9]+\.[0-9]+\.[0-9]+\.[0-9]+)$ ]]; then
            printf '%s:%s\n' "''${BASH_REMATCH[1]}" "$port"
            return 0
          elif [[ -n "$raw_v6" ]]; then
            printf '[%s]:%s\n' "$raw_v6" "$port"
            return 0
          fi
          sleep 2
        done
        echo "airvpn-netns-up: failed to resolve endpoint '$host' (network offline?)" >&2
        return 1
      }

      # Clean up any stale state from a previous crash/restart
      ip link del "$WG_IFACE" 2>/dev/null || true
      ip link del "$HOST_VETH" 2>/dev/null || true
      ip netns del "$NETNS" 2>/dev/null || true

      RESOLVED_ENDPOINT="$(resolve_endpoint "$ENDPOINT")"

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
      # The encrypted outer UDP socket stays anchored in the root namespace (physical WAN)
      # while decrypted traffic lives strictly inside $NETNS.
      ip link add "$WG_IFACE" type wireguard
      ip link set "$WG_IFACE" netns "$NETNS"

      wg_args=(
        set "$WG_IFACE"
        fwmark "$WG_FWMARK"
        private-key "$PRIVKEY_FILE"
      )
      [[ -n "$LISTEN_PORT" ]] && wg_args+=(listen-port "$LISTEN_PORT")
      wg_args+=(
        peer "$SERVER_PUBKEY"
        endpoint "$RESOLVED_ENDPOINT"
        persistent-keepalive "$KEEPALIVE"
      )
      [[ -n "$PSK_FILE" ]] && wg_args+=(preshared-key "$PSK_FILE")
      if [[ -n "$IPV6_ADDR" ]]; then
        wg_args+=(allowed-ips "0.0.0.0/0,::/0")
      else
        wg_args+=(allowed-ips "0.0.0.0/0")
      fi

      ip netns exec "$NETNS" wg "''${wg_args[@]}"

      if [[ -z "$(ip netns exec "$NETNS" wg show "$WG_IFACE" peers)" ]]; then
        echo "airvpn-netns-up: WireGuard peer was not added — check serverPublicKey." >&2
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

      # Create veth bridge between host and $NETNS (local port proxies, full-tunnel, exit-node)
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

      ip netns exec "$NETNS" sysctl -qw net.ipv4.ip_forward=1
      ip netns exec "$NETNS" sysctl -qw net.ipv4.conf.all.rp_filter=2
      [[ -n "$IPV6_ADDR" ]] && ip netns exec "$NETNS" sysctl -qw net.ipv6.conf.all.forwarding=1

      # Strict killswitch + NAT firewall inside $NETNS
      ip netns exec "$NETNS" nft -f - <<EOF
      flush ruleset

      table inet airvpn_ns {
        ${lib.optionalString (cfg.inboundForwards != [ ]) ''
          chain prerouting {
            type nat hook prerouting priority dstnat; policy accept;
            ${lib.concatMapStringsSep "\n      " (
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
          ${lib.optionalString (resolved.forwardedPorts != [ ]) ''
            iifname "$WG_IFACE" tcp dport { ${lib.concatMapStringsSep ", " toString resolved.forwardedPorts} } accept
            iifname "$WG_IFACE" udp dport { ${lib.concatMapStringsSep ", " toString resolved.forwardedPorts} } accept
          ''}
        }

        chain forward {
          type filter hook forward priority filter; policy drop;
          ct state established,related accept
          iifname "$NS_VETH" oifname "$WG_IFACE" tcp flags syn tcp option maxseg size set rt mtu
          iifname "$NS_VETH" oifname "$WG_IFACE" accept
          ${lib.concatMapStringsSep "\n    " (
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
          ${lib.concatMapStringsSep "\n    " (
            f:
            ''iifname "$WG_IFACE" oifname "$NS_VETH" ip daddr ''${HOST_IP4}/32 ${f.protocol} dport ${toString f.to} masquerade''
          ) cfg.inboundForwards}
        }
      }
      EOF

      # Record live AirVPN public IPv4 for host services (e.g. Simple Voice Chat)
      mkdir -p /run/airvpn
      chmod 0755 /run/airvpn
      exit_ip4="$(
        ip netns exec "$NETNS" unshare --mount --propagation slave -- bash -c '
          ${common.isolateDnsSocketsCmd}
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
in
{
  options.custom.services.airvpn.confinement = {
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
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion =
          let
            inboundPorts = map (f: f.from) cfg.inboundForwards;
          in
          !(lib.any (p: lib.elem p inboundPorts) resolved.forwardedPorts);
        message = "custom.services.airvpn: a port in forwardedPorts conflicts with inboundForwards (both cannot claim the same WireGuard port).";
      }
    ];

    systemd = {
      tmpfiles.rules = [
        "d /etc/netns/${ns.namespace} 0755 root root -"
      ];

      services.airvpn-netns = {
        description = "AirVPN WireGuard isolated network namespace (${ns.namespace})";
        wantedBy = lib.optionals resolved.needsBootNetns [ "multi-user.target" ];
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
    };
  };
}
