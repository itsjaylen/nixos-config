{ config, inputs, ... }:
let
  appSecrets = ../../../../secrets/server/apps.yaml;
in
{
  imports = [ inputs.twitch-event-listener.nixosModules.default ];

  sops.secrets."twitch-event-listener/env" = {
    sopsFile = appSecrets;
    owner = "root";
    mode = "0400";
    restartUnits = [
      "twitch-event-listener-web.service"
      "twitch-event-listener-worker.service"
    ];
  };

  services.twitch-event-listener = {
    enable = true;
    splitWorker = true;
    database.createLocally = true;
    environmentFile = config.sops.secrets."twitch-event-listener/env".path;
    openFirewall = true;

    settings = {
      web = {
        addr = "0.0.0.0:8026";
        trust_proxy = true;
        log_requests = true;
      };

      rate_limit = {
        enabled = true;
        scrape_requests = 3;
        scrape_window = "10m";
        api_requests_per_minute = 120;
        api_burst = 30;
      };

      privacy = {
        blocked_channels = [
          "jaylencrazy1"
          "jaylenbot"
        ];
        blocked_users = [
          "jaylencrazy1"
          "434935377"
          "jaylenbot"
          "100029373"
        ];
      };

      worker = {
        concurrency = 6;
        max_queue = 50;
        auto_refresh_interval = "6h";
      };

      auto_queue = {
        enabled = true;
        window_start = "03:00"; # Run after the 02:00 daily Restic backup
        window_end = "07:00";
        timezone = config.time.timeZone;
        max_new_per_night = 5;
        sync_custom_rustlogs = true;
        helix = {
          enabled = true;
          top_n = 100;
          languages = [ "en" ];
          sample_interval = "4h";
        };
      };

      scraper = {
        user_agent = "twitch-event-listener/1.0 (+https://itsjaylen.com)";
        direct_sharding = true;
        prefer_custom_rustlogs = true;
        custom_rustlogs = [
          {
            name = "local-rustlog";
            url = "http://127.0.0.1:8025";
            public_url = ""; # Keep private localhost/LAN URL hidden in UI links
            delay = "10ms";
            enabled = true;
            priority = 100;
          }
        ];
      };
    };
  };

  # Ensure both services wait for postgresql-setup (DB/role creation) via postgresql.target
  # and prefer starting after local rustlog without hard-failing if rustlog restarts.
  systemd.services.twitch-event-listener-web = {
    after = [
      "postgresql.target"
      "rustlog.service"
    ];
    requires = [ "postgresql.target" ];
    wants = [ "rustlog.service" ];
  };

  systemd.services.twitch-event-listener-worker = {
    after = [
      "postgresql.target"
      "rustlog.service"
    ];
    requires = [ "postgresql.target" ];
    wants = [ "rustlog.service" ];
  };

  # Expose twitch-log-cli on server for maintenance (-repair, -purge-channel, -run-auto-queue, etc.)
  environment.systemPackages = [ config.services.twitch-event-listener.package ];
}
