{ config, lib, ... }:
let
  cfg = config.custom.services.monitoring.nodeExporter;
in
{
  options.custom.services.monitoring.nodeExporter = {
    enable = lib.mkEnableOption "Prometheus node exporter";

    port = lib.mkOption {
      type = lib.types.port;
      default = 9100;
      description = "Port for the Prometheus node exporter.";
    };

    listenAddress = lib.mkOption {
      type = lib.types.str;
      default = "0.0.0.0";
      description = "Address for the Prometheus node exporter to listen on.";
    };

    enabledCollectors = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Extra Prometheus node exporter collectors to enable.";
    };

    openFirewall = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Open the node exporter TCP port in the firewall.";
    };
  };

  config = lib.mkIf cfg.enable {
    services.prometheus.exporters.node = {
      enable = true;
      inherit (cfg) port listenAddress enabledCollectors;
    };

    networking.firewall.allowedTCPPorts = lib.mkIf cfg.openFirewall [ cfg.port ];
  };
}
