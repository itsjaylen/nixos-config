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
  };
}
