{ config, inputs, ... }:
let
  appSecrets = ../../../../secrets/server/apps.yaml;
in
{
  imports = [ inputs.aiostreams.nixosModules.default ];

  sops.secrets."aiostreams/env" = {
    sopsFile = appSecrets;
    owner = "root";
    mode = "0400";
    restartUnits = [ "aiostreams.service" ];
  };

  services.aiostreams = {
    enable = true;
    baseUrl = "https://aiostreams.itsjaylen.com";
    port = 3233;
    openFirewall = true;

    # Connect to local PostgreSQL over Unix socket using peer auth (user = aiostreams)
    databaseUri = "postgresql:///aiostreams?host=/run/postgresql&user=aiostreams";

    # Reuse the shared local Redis instance (services.redis.servers.main) on DB 2
    # to isolate AIOStreams keys from Immich (DB 0) and AIOMetadata (DB 1)
    redis = {
      createLocally = false;
      uri = "redis://127.0.0.1:6379/2";
    };

    helpers = {
      ffprobe = true;
      mimalloc = true;
      engine = false;
      impersonate = false;
    };

    # Non-secret bootstrap variables (runtime settings are managed via the dashboard)
    settings = {
      LOG_LEVEL = "info";
      SETTINGS_REFRESH_INTERVAL = 0;
      REGEX_FILTER_ACCESS = "all";
      SEL_SYNC_ACCESS = "all";
    };

    # Secret bootstrap variables (SECRET_KEY, optional AIOSTREAMS_AUTH) from SOPS
    environmentFiles = [
      config.sops.secrets."aiostreams/env".path
    ];
  };

  systemd.services.aiostreams = {
    after = [
      "postgresql.target"
      "redis-main.service"
    ];
    requires = [
      "postgresql.target"
      "redis-main.service"
    ];
  };
}
