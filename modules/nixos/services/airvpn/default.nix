{
  config,
  lib,
  pkgs,
  host,
  ...
}:
let
  common = import ./common.nix { inherit lib pkgs; };
  cfg = config.custom.services.airvpn;
  ns = cfg.confinement;
  resolved = common.collectConfinements config;
in
{
  imports = [
    ./netns.nix
    ./confinement.nix
    ./full-tunnel.nix
    ./exit-node.nix
    ./cli.nix
  ];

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
      description = "Optional device IPv6 Address (with CIDR). When null, IPv6 is disabled inside the namespace and blackholed during full-tunnel mode.";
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
      description = "Optional fixed local UDP listen port for WireGuard (null uses an ephemeral port).";
    };

    sopsFile = lib.mkOption {
      type = lib.types.path;
      default =
        if config.custom.profiles.workstation.enable then
          ../../../../secrets/workstation.yaml
        else
          ../../../../secrets/server/airvpn.yaml;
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
      description = "AirVPN forwarded ports (TCP and UDP) allowed inbound on WireGuard into the isolated namespace (merged with per-unit `vpnConfinement.forwardedPorts`).";
    };

    inboundForwards = lib.mkOption {
      type = lib.types.listOf common.inboundForwardType;
      default = [ ];
      example = [
        {
          from = 16187;
          to = 24454;
          protocol = "udp";
        }
      ];
      description = "Forward inbound AirVPN ports from WireGuard directly to host services over the veth bridge via kernel nftables DNAT+SNAT.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = cfg.serverPublicKey != "";
        message = "custom.services.airvpn.serverPublicKey must be set.";
      }
      {
        assertion = cfg.ipv4Address != "";
        message = "custom.services.airvpn.ipv4Address must be set (e.g. 10.x.x.x/32).";
      }
      {
        assertion = cfg.dns != [ ];
        message = "custom.services.airvpn.dns must contain at least one DNS server (e.g. [ \"10.128.0.1\" ]).";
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

    networking = {
      networkmanager = {
        unmanaged = [
          "interface-name:${cfg.interface}"
          "interface-name:${ns.hostVeth}"
        ];

        # Re-attempt bringing up airvpn-netns when Wi-Fi/Ethernet connects on hosts with boot-time VPN consumers
        dispatcherScripts = lib.optionals resolved.needsBootNetns [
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
      };
    };
  };
}
