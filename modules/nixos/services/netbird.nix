{
  config,
  lib,
  ...
}:
let
  cfg = config.custom.services.netbird;
in
{
  options.custom.services.netbird = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Enable NetBird mesh VPN client.";
    };

    managementUrl = lib.mkOption {
      type = lib.types.str;
      default = "https://netbird.itsjaylen.com:443";
      description = "NetBird management server URL.";
    };

    adminUrl = lib.mkOption {
      type = lib.types.str;
      default = cfg.managementUrl;
      description = "NetBird admin/dashboard URL.";
    };

    port = lib.mkOption {
      type = lib.types.port;
      default = 51820;
      description = "UDP port for WireGuard peer-to-peer traffic.";
    };

    interface = lib.mkOption {
      type = lib.types.str;
      default = "wt0";
      description = "WireGuard interface name managed by NetBird.";
    };

    disableDns = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Disable NetBird DNS management (recommended on hosts running a local DNS server like AdGuard Home).";
    };

    disableClientRoutes = lib.mkOption {
      type = lib.types.bool;
      default = config.custom.profiles.server.enable;
      description = "Ignore NetBird client/exit-node routes pushed by management (default true on server-profile hosts so LAN servers never lose internet to an exit node).";
    };

    # Flip to true after adding `netbird_setup_key` to `secrets/common.yaml`
    # once the self-hosted NetBird server is up and a reusable setup key is created.
    autoLogin = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Automatically enroll the peer using the SOPS-managed setup key (`netbird_setup_key` in secrets/common.yaml).";
    };

    ui = lib.mkOption {
      type = lib.types.bool;
      default = config.custom.profiles.workstation.enable;
      description = "Install the NetBird desktop tray/GUI wrapper (`netbird-ui`).";
    };
  };

  config = lib.mkIf cfg.enable {
    sops.secrets."netbird_setup_key" = lib.mkIf cfg.autoLogin {
      sopsFile = ../../../secrets/common.yaml;
      mode = "0400";
    };

    services.netbird = {
      ui.enable = cfg.ui;

      clients.default = {
        name = "netbird";
        inherit (cfg) port interface;
        hardened = false;
        openFirewall = true;
        openInternalFirewall = true;

        environment = {
          NB_MANAGEMENT_URL = cfg.managementUrl;
          NB_ADMIN_URL = cfg.adminUrl;
        }
        // lib.optionalAttrs cfg.disableDns {
          NB_DISABLE_DNS = "true";
        };

        config = {
          DisableClientRoutes = cfg.disableClientRoutes;
          DisableDNS = cfg.disableDns;
        };

        login = lib.mkIf cfg.autoLogin {
          enable = true;
          setupKeyFile = config.sops.secrets."netbird_setup_key".path;
        };
      };
    };

    networking.firewall.trustedInterfaces = [ cfg.interface ];

    # Pre-trust NetBird mesh peers' SSH host keys so non-interactive SSH
    # clients (e.g. rex-rune with StrictHostKeyChecking=yes) work without
    # manual ~/.ssh/known_hosts bootstrapping on every host.
    programs.ssh.knownHosts = {
      "netbird-server" = {
        hostNames = [ "server.netbird.selfhosted" ];
        publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIE/0NnftI6sYxO1mAeJrTlAnj3bqqgFtXoWiqGP2lokb";
      };
      "netbird-compute" = {
        hostNames = [ "compute.netbird.selfhosted" ];
        publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINUsZg4CEYxqgLPAx9lQ/b8FS9ylsXuuhK5aEy2FiHGH";
      };
      "netbird-k3s-agent" = {
        hostNames = [ "k3s-agent.netbird.selfhosted" ];
        publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICPwWx+1/EOctl0xmz7YdDb8asPodFnsV0AKpDs6WRm7";
      };
      "netbird-desktop" = {
        hostNames = [ "desktop.netbird.selfhosted" ];
        publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJxyx0FSFYx9zz1ZJ4h9btLZjWIqyAPnQvJQjEQtIVD5";
      };
      "netbird-laptop" = {
        hostNames = [ "laptop.netbird.selfhosted" ];
        publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPONrTIkfNGsMQpGHoVrprPssXc6d2uFZC2mPIU64LOV";
      };
    };
  };
}
