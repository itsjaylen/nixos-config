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

      # Declaratively enable AIOStreams' built-in single-IP stream proxy (/api/v1/proxy/...)
      # so multiplayer Dream Displays watch parties (and all streams) egress through this
      # server's single IP instead of triggering multi-IP debrid limits.
      # Matching DEFAULT_PROXY_CREDENTIALS / FORCE_PROXY_CREDENTIALS are stored in SOPS
      # `secrets/server/apps.yaml` under `aiostreams/env` (reusing AIOSTREAMS_AUTH).
      DEFAULT_PROXY_ENABLED = true;
      DEFAULT_PROXY_ID = "builtin";
      DEFAULT_PROXY_URL = "https://aiostreams.itsjaylen.com";
      DEFAULT_PROXY_PUBLIC_URL = "https://aiostreams.itsjaylen.com";

      FORCE_PROXY_ENABLED = true;
      FORCE_PROXY_ID = "builtin";
      FORCE_PROXY_URL = "https://aiostreams.itsjaylen.com";
      FORCE_PROXY_PUBLIC_URL = "https://aiostreams.itsjaylen.com";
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
