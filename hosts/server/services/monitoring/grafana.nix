{ config, ... }:

{
  sops.secrets = {
    "grafana_admin_password" = {
      sopsFile = ../../../../secrets/server/monitoring.yaml;
      owner = "grafana";
    };
    "grafana_secret_key" = {
      sopsFile = ../../../../secrets/server/monitoring.yaml;
      owner = "grafana";
    };
  };

  services.grafana = {
    enable = true;
    settings = {
      server = {
        http_addr = "0.0.0.0";
        http_port = 3001;
        serve_from_sub_path = false;
      };
      security = {
        admin_password = "$__file{${config.sops.secrets."grafana_admin_password".path}}";
        secret_key = "$__file{${config.sops.secrets."grafana_secret_key".path}}";
        cookie_secure = false;
      };
      "auth.anonymous" = {
        enabled = true;
        org_role = "Viewer";
      };
    };

    # Moved under services.grafana
    provision = {
      enable = true;
      datasources.settings.datasources = [
        {
          name = "K3s Prometheus";
          type = "prometheus";
          url = "http://192.168.50.188:30090"; # or 192.168.50.239 if server is down
          access = "proxy";
          isDefault = true;
        }
        {
          name = "Loki";
          type = "loki";
          url = "http://127.0.0.1:3100";
          access = "proxy";
        }
      ];
    };
  };

  networking.firewall.allowedTCPPorts = [ 3001 ];
}
