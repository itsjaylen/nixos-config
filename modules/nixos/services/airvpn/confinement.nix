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

  vpnConfinementOptions = {
    enable = lib.mkEnableOption "confine this unit strictly inside the AirVPN network namespace";

    portMappings = lib.mkOption {
      type = lib.types.listOf common.portMappingType;
      default = [ ];
      description = "Local host-to-namespace port proxies for reaching this confined service/container from localhost or LAN.";
    };

    forwardedPorts = lib.mkOption {
      type = lib.types.listOf lib.types.port;
      default = [ ];
      description = "Public AirVPN forwarded ports (TCP and UDP) allowed inbound on WireGuard for this unit.";
    };
  };

  ociBackend = config.virtualisation.oci-containers.backend;

  tcpMappings = builtins.filter (m: m.protocol == "tcp") resolved.portMappings;
  udpMappings = builtins.filter (m: m.protocol == "udp") resolved.portMappings;

  mkSocatCmd =
    m:
    let
      proto = if m.protocol == "udp" then "UDP4" else "TCP4";
    in
    "${pkgs.socat}/bin/socat ${proto}-LISTEN:${toString m.from},bind=${lib.escapeShellArg m.listenAddress},fork,reuseaddr ${proto}:${lib.escapeShellArg ns.nsIp4}:${toString m.to} &";

  proxiesScript = pkgs.writeShellApplication {
    name = "airvpn-proxies";
    runtimeInputs = with pkgs; [
      coreutils
      socat
    ];
    text =
      if resolved.portMappings == [ ] then
        ''
          exit 0
        ''
      else
        ''
          set -euo pipefail

          pids=()
          # shellcheck disable=SC2329
          cleanup() {
            for pid in "''${pids[@]}"; do
              kill "$pid" 2>/dev/null || true
            done
            wait 2>/dev/null || true
          }
          trap cleanup EXIT INT TERM

          ${lib.concatMapStringsSep "\n" (m: ''
            ${mkSocatCmd m}
            pids+=($!)
          '') resolved.portMappings}

          # Exit non-zero if any listener dies so systemd restarts the proxy group cleanly
          wait -n
          exit 1
        '';
  };
in
{
  # ---------------------------------------------------------------------------
  # Declarative Nix VPN Interface: per-service & per-OCI-container opt-in
  # ---------------------------------------------------------------------------
  options = {
    systemd.services = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submodule (
          { config, ... }:
          {
            options.vpnConfinement = vpnConfinementOptions;

            config = lib.mkIf config.vpnConfinement.enable {
              bindsTo = [ "airvpn-netns.service" ];
              after = [ "airvpn-netns.service" ];
              serviceConfig = {
                NetworkNamespacePath = "/var/run/netns/${ns.namespace}";
                BindReadOnlyPaths = [
                  "/etc/netns/${ns.namespace}/resolv.conf:/etc/resolv.conf"
                ];
                # Prevent glibc from querying host nscd or systemd-resolved sockets
                InaccessiblePaths = [
                  "-/run/nscd"
                  "-/run/systemd/resolve/io.systemd.Resolve"
                ];
              };
            };
          }
        )
      );
    };

    virtualisation.oci-containers.containers = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submodule (
          { config, ... }:
          {
            options.vpnConfinement = vpnConfinementOptions;

            config = lib.mkIf config.vpnConfinement.enable {
              extraOptions = [
                "--network=ns:/var/run/netns/${ns.namespace}"
              ]
              ++ map (d: "--dns=${d}") cfg.dns;
            };
          }
        )
      );
    };

    # Centralized confinement options (still supported alongside per-unit `vpnConfinement`)
    custom.services.airvpn.confinement = {
      services = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        example = [ "qbittorrent" ];
        description = "Systemd service names (without .service) strictly confined inside the AirVPN namespace. Prefer `systemd.services.<name>.vpnConfinement.enable = true;` in service modules.";
      };

      ociContainers = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        example = [ "my-public-service" ];
        description = "OCI container names confined strictly inside the AirVPN namespace. Prefer `virtualisation.oci-containers.containers.<name>.vpnConfinement.enable = true;`.";
      };

      portMappings = lib.mkOption {
        type = lib.types.listOf common.portMappingType;
        default = [ ];
        description = "Additional host-to-namespace port proxies (merged with per-service/container `vpnConfinement.portMappings`).";
      };
    };
  };

  config = lib.mkMerge [
    # Safety guard: never allow a unit requesting VPN confinement to start without AirVPN enabled
    {
      assertions = [
        {
          assertion = cfg.enable || (resolved.svcNames == [ ] && resolved.ociNames == [ ]);
          message = "One or more services/containers enabled `vpnConfinement`, but `custom.services.airvpn.enable` is false.";
        }
      ];
    }

    (lib.mkIf cfg.enable {
      # Delegate legacy centralized lists into the per-unit `vpnConfinement` interface
      virtualisation.oci-containers.containers = builtins.listToAttrs (
        map (name: {
          inherit name;
          value.vpnConfinement.enable = true;
        }) ns.ociContainers
      );

      networking.firewall = {
        allowedTCPPorts = map (m: m.from) (builtins.filter (m: m.openFirewall) tcpMappings);
        allowedUDPPorts = map (m: m.from) (builtins.filter (m: m.openFirewall) udpMappings);
      };

      systemd.services = lib.mkMerge [
        (builtins.listToAttrs (
          map (name: {
            inherit name;
            value.vpnConfinement.enable = true;
          }) ns.services
        ))
        (builtins.listToAttrs (
          map (name: {
            name = "${ociBackend}-${name}";
            value = {
              bindsTo = [ "airvpn-netns.service" ];
              after = [ "airvpn-netns.service" ];
            };
          }) resolved.ociNames
        ))
        {
          airvpn-proxies = {
            description = "AirVPN host-to-namespace local port proxies";
            bindsTo = [ "airvpn-netns.service" ];
            after = [ "airvpn-netns.service" ];
            wantedBy = lib.optionals (resolved.portMappings != [ ]) [ "multi-user.target" ];
            restartTriggers = [ proxiesScript ];
            serviceConfig = {
              ExecStart = "${proxiesScript}/bin/airvpn-proxies";
              KillMode = "control-group";
              ProtectSystem = "strict";
              ProtectHome = true;
              NoNewPrivileges = true;
              PrivateTmp = true;
              PrivateDevices = true;
              ProtectKernelTunables = true;
              ProtectControlGroups = true;
              RestrictSUIDSGID = true;
              Restart = "on-failure";
              RestartSec = 2;
            };
          };
        }
      ];
    })
  ];
}
