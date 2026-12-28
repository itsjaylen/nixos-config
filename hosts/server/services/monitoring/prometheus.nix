{ config, ... }:
{
  sops.secrets."postgres_exporter_env" = {
    sopsFile = ../../../../secrets/server/monitoring.yaml;
    owner = "postgres-exporter";
    group = "postgres-exporter";
    mode = "0400";
  };

  # PostgreSQL metric exporter (bound to 0.0.0.0 so K3s Prometheus can scrape it too)
  services.prometheus.exporters.postgres = {
    enable = true;
    port = 9187;
    listenAddress = "0.0.0.0";
    environmentFile = config.sops.secrets."postgres_exporter_env".path;
  };

  # Local Prometheus daemon (mirrors host & cluster node metrics alongside K3s Prometheus)
  services.prometheus = {
    enable = true;
    listenAddress = "127.0.0.1";
    port = 9090;

    scrapeConfigs = [
      {
        job_name = "node";
        static_configs = [
          {
            targets = [ "127.0.0.1:9100" ];
            labels.instance = "server";
          }
          {
            targets = [ "192.168.50.232:9100" ];
            labels.instance = "compute";
          }
          {
            targets = [ "192.168.50.239:9100" ];
            labels.instance = "k3s-agent";
          }
        ];
      }
      {
        job_name = "gitea";
        static_configs = [
          { targets = [ "127.0.0.1:3000" ]; }
        ];
      }
      {
        job_name = "postgres";
        static_configs = [
          { targets = [ "127.0.0.1:9187" ]; }
        ];
      }
      {
        job_name = "clickhouse";
        static_configs = [
          { targets = [ "127.0.0.1:9363" ]; }
        ];
      }
      {
        job_name = "aglaea";
        static_configs = [
          { targets = [ "127.0.0.1:5566" ]; }
        ];
      }
    ];
  };

  networking.firewall.allowedTCPPorts = [
    9187
    30090
  ];
}
