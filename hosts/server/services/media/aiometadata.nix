{ config, inputs, ... }:
let
  appSecrets = ../../../../secrets/server/apps.yaml;
in
{
  imports = [ inputs.aiometadata.nixosModules.default ];

  sops.secrets."aiometadata/env" = {
    sopsFile = appSecrets;
    owner = "root";
    mode = "0400";
    restartUnits = [ "aiometadata.service" ];
  };

  services.aiometadata = {
    enable = true;
    hostName = "https://aiometadata.itsjaylen.com";
    port = 3232;
    openFirewall = true;

    # Connect to local PostgreSQL over Unix socket using peer auth (user = aiometadata)
    databaseUri = "postgresql:///aiometadata?host=/run/postgresql&user=aiometadata";

    # Reuse the shared local Redis instance (services.redis.servers.main) on DB 1
    # to isolate AIOMetadata cache keys from Immich (DB 0)
    redis = {
      createLocally = false;
      url = "redis://127.0.0.1:6379/1";
    };

    imageCache.enable = true;

    # Local LumiereDB container (bound to 127.0.0.1:9991, ~5 GB in /var/lib/lumiere-db)
    lumiereDb = {
      createLocally = true;
      timeZone = config.time.timeZone;
      port = 9991;
      suggestEnabled = true;
    };

    # Non-secret environment variables (see .env.example)
    settings = {
      LOG_LEVEL = "info";
      JELLYFIN_API_ENABLED = true;
      META_COLD_STORE_ENABLED = true;
      LUMIERE_API_BASE = "http://127.0.0.1:9991";
    };

    # Secret environment variables (ADMIN_KEY, API keys, etc.) from SOPS
    environmentFiles = [
      config.sops.secrets."aiometadata/env".path
    ];
  };

  systemd.services.aiometadata = {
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
