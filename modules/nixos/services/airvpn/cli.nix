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
  en = cfg.exitNode;
  resolved = common.collectConfinements config;

  hasIpv6 = cfg.ipv6Address != null;

  # Privilege-dropping helpers invoked via sudo by `airvpn-run` / `airvpn-bypass`
  airvpnNetnsExec = pkgs.writeShellScriptBin "airvpn-netns-exec" ''
    set -euo pipefail
    NETNS=${lib.escapeShellArg ns.namespace}

    if [[ ! -e "/var/run/netns/$NETNS" ]]; then
      ${pkgs.systemd}/bin/systemctl start airvpn-netns.service
    fi
    if [[ -z "''${SUDO_UID:-}" || -z "''${SUDO_GID:-}" || -z "''${SUDO_USER:-}" ]]; then
      echo "airvpn-netns-exec must be invoked via sudo (use 'airvpn-run <cmd>')" >&2
      exit 1
    fi

    USER_GROUPS="$(${pkgs.coreutils}/bin/id -G "$SUDO_USER" | ${pkgs.coreutils}/bin/tr ' ' ',')"

    exec ${pkgs.iproute2}/bin/ip netns exec "$NETNS" \
      ${pkgs.util-linux}/bin/unshare --mount --propagation slave -- \
      ${pkgs.bash}/bin/bash -c '
        ${common.isolateDnsSocketsCmd}
        exec ${pkgs.util-linux}/bin/setpriv \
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
      if [[ ! -e "/var/run/netns/${ns.namespace}" ]]; then
        ${pkgs.systemd}/bin/systemctl start airvpn-netns.service
      fi
      exec ${pkgs.iproute2}/bin/ip netns exec ${lib.escapeShellArg ns.namespace} \
        ${pkgs.util-linux}/bin/unshare --mount --propagation slave -- \
        ${pkgs.bash}/bin/bash -c '
          ${common.isolateDnsSocketsCmd}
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
      FULL_ENABLED=${lib.boolToString ft.enable}
      EXIT_ENABLED=${lib.boolToString en.enable}
      HAS_PERSISTENT=${lib.boolToString resolved.hasPersistentConsumers}

      usage() {
        cat <<'EOF'
      Usage: airvpn <command>

      Commands:
        up                        Enable host-wide AirVPN tunnel (with split-tunneling & killswitch)
        down                      Disable host-wide AirVPN tunnel (isolated netns & confined services stay up)
        toggle                    Toggle host-wide AirVPN tunnel on/off
        exit-node <on|off|toggle> Route Tailscale/NetBird exit-node clients through AirVPN (or home WAN)
        status                    Show tunnel, namespace, exit-node, WireGuard, and confined service status
        check                     Verify public exit IPs (host, isolated netns, and bypass)
        reconnect                 Restart AirVPN WireGuard namespace (re-resolves endpoint)
        run <cmd...>              Run a command strictly inside the isolated AirVPN namespace
        bypass <cmd...>           Run a command bypassing the host-wide AirVPN tunnel
      EOF
      }

      require_feature() {
        local enabled="$1" msg="$2"
        if [[ "$enabled" != "true" ]]; then
          echo "$msg" >&2
          exit 1
        fi
      }

      stop_netns_if_unused() {
        if [[ "$HAS_PERSISTENT" == "true" ]]; then
          return 1
        fi
        if [[ "$FULL_ENABLED" == "true" ]] && systemctl is-active --quiet airvpn-full-tunnel.service; then
          return 1
        fi
        if [[ "$EXIT_ENABLED" == "true" ]] && systemctl is-active --quiet airvpn-exit-node.service; then
          return 1
        fi
        /run/wrappers/bin/sudo ${pkgs.systemd}/bin/systemctl stop airvpn-netns.service
        return 0
      }

      cmd="''${1:-status}"
      shift || true

      case "$cmd" in
        up)
          require_feature "$FULL_ENABLED" "Host full-tunnel is disabled on this host (custom.services.airvpn.fullTunnel.enable = false)."
          /run/wrappers/bin/sudo ${pkgs.systemd}/bin/systemctl start airvpn-full-tunnel.service
          echo "AirVPN full-tunnel: ON (mode=${ft.routingMode}, killswitch=${lib.boolToString ft.killswitch})"
          ;;
        down)
          require_feature "$FULL_ENABLED" "Host full-tunnel is disabled on this host."
          /run/wrappers/bin/sudo ${pkgs.systemd}/bin/systemctl stop airvpn-full-tunnel.service
          if stop_netns_if_unused; then
            echo "AirVPN full-tunnel: OFF"
          else
            echo "AirVPN full-tunnel: OFF (isolated namespace '$NETNS' remains active)"
          fi
          ;;
        toggle)
          require_feature "$FULL_ENABLED" "Host full-tunnel is disabled on this host."
          if systemctl is-active --quiet airvpn-full-tunnel.service; then
            /run/wrappers/bin/sudo ${pkgs.systemd}/bin/systemctl stop airvpn-full-tunnel.service
            stop_netns_if_unused || true
            echo "AirVPN full-tunnel: OFF"
          else
            /run/wrappers/bin/sudo ${pkgs.systemd}/bin/systemctl start airvpn-full-tunnel.service
            echo "AirVPN full-tunnel: ON"
          fi
          ;;
        exit-node)
          require_feature "$EXIT_ENABLED" "Exit-node AirVPN routing is disabled on this host (custom.services.airvpn.exitNode.enable = false)."
          sub="''${1:-status}"
          case "$sub" in
            on|up|start)
              /run/wrappers/bin/sudo ${pkgs.systemd}/bin/systemctl start airvpn-exit-node.service
              echo "Exit-node routing via AirVPN: ON (interfaces: ${lib.concatStringsSep ", " en.interfaces})"
              ;;
            off|down|stop)
              /run/wrappers/bin/sudo ${pkgs.systemd}/bin/systemctl stop airvpn-exit-node.service
              stop_netns_if_unused || true
              echo "Exit-node routing via AirVPN: OFF (exit-node clients now use direct host WAN)"
              ;;
            toggle)
              if systemctl is-active --quiet airvpn-exit-node.service; then
                /run/wrappers/bin/sudo ${pkgs.systemd}/bin/systemctl stop airvpn-exit-node.service
                stop_netns_if_unused || true
                echo "Exit-node routing via AirVPN: OFF (direct host WAN)"
              else
                /run/wrappers/bin/sudo ${pkgs.systemd}/bin/systemctl start airvpn-exit-node.service
                echo "Exit-node routing via AirVPN: ON"
              fi
              ;;
            status)
              en_state="$(systemctl is-active airvpn-exit-node.service || true)"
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
          [[ "$FULL_ENABLED" == "true" ]] && systemctl is-active --quiet airvpn-full-tunnel.service && was_full=1
          [[ "$EXIT_ENABLED" == "true" ]] && systemctl is-active --quiet airvpn-exit-node.service && was_exit=1
          /run/wrappers/bin/sudo ${pkgs.systemd}/bin/systemctl restart airvpn-netns.service
          (( was_full == 1 )) && /run/wrappers/bin/sudo ${pkgs.systemd}/bin/systemctl start airvpn-full-tunnel.service
          (( was_exit == 1 )) && /run/wrappers/bin/sudo ${pkgs.systemd}/bin/systemctl start airvpn-exit-node.service
          echo "AirVPN reconnected."
          ;;
        status)
          ns_state="$(systemctl is-active airvpn-netns.service || true)"
          echo "Isolated namespace ($NETNS): $ns_state"
          if [[ "$FULL_ENABLED" == "true" ]]; then
            ft_state="$(systemctl is-active airvpn-full-tunnel.service || true)"
            echo "Host full-tunnel:            $ft_state (mode=${ft.routingMode}, killswitch=${lib.boolToString ft.killswitch})"
          else
            echo "Host full-tunnel:            disabled (confinement-only host)"
          fi
          if [[ "$EXIT_ENABLED" == "true" ]]; then
            en_state="$(systemctl is-active airvpn-exit-node.service || true)"
            echo "Exit-node via AirVPN:        $en_state (interfaces: ${lib.concatStringsSep ", " en.interfaces}, killswitch=${lib.boolToString en.killswitch})"
          fi
          ${lib.optionalString (resolved.svcNames != [ ]) ''
            echo "Confined services:           ${lib.concatStringsSep ", " resolved.svcNames}"
          ''}
          ${lib.optionalString (resolved.ociNames != [ ]) ''
            echo "Confined OCI containers:     ${lib.concatStringsSep ", " resolved.ociNames}"
          ''}
          ${lib.optionalString (resolved.forwardedPorts != [ ]) ''
            echo "Forwarded ports:             ${lib.concatMapStringsSep ", " toString resolved.forwardedPorts}"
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
          if systemctl is-active --quiet airvpn-netns.service; then
            echo -n "AirVPN IPv4:   "
            fetch_ip -4 ${airvpnRun}/bin/airvpn-run
            ${lib.optionalString hasIpv6 ''
              echo -n "AirVPN IPv6:   "
              fetch_ip -6 ${airvpnRun}/bin/airvpn-run
            ''}
          fi
          if [[ "$FULL_ENABLED" == "true" ]] && systemctl is-active --quiet airvpn-full-tunnel.service; then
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

  systemctlUnits = [
    "airvpn-netns.service"
    "airvpn-full-tunnel.service"
    "airvpn-exit-node.service"
  ];

  systemctlActions = [
    "start"
    "stop"
    "restart"
  ];
in
{
  config = lib.mkIf cfg.enable {
    users.groups.airvpn-bypass = { };

    environment.systemPackages = with pkgs; [
      wireguard-tools
      airvpnCtl
      airvpnRun
      airvpnBypass
    ];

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
            command = "${pkgs.iproute2}/bin/ip netns exec ${ns.namespace} ${pkgs.wireguard-tools}/bin/wg show ${cfg.interface}";
            options = [ "NOPASSWD" ];
          }
        ]
        ++ lib.concatMap (
          unit:
          map (action: {
            command = "${pkgs.systemd}/bin/systemctl ${action} ${unit}";
            options = [ "NOPASSWD" ];
          }) systemctlActions
        ) systemctlUnits;
      }
    ];
  };
}
