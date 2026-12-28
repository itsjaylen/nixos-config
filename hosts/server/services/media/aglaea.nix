{ config, inputs, ... }:
let
  appSecrets = ../../../../secrets/server/apps.yaml;
  # Change these if you want a different bot display name or shared Postgres DB name
  # (if changing dbName, also update the matching entry in hosts/server/services/data/postgresql.nix).
  botName = "jbot";
  dbName = "aglaea";
in
{
  imports = [ inputs.aglaea.nixosModules.default ];

  sops.secrets."aglaea/env" = {
    sopsFile = appSecrets;
    owner = "root";
    mode = "0400";
    restartUnits = [ "aglaea.service" ];
  };

  services.aglaea.instances.main = {
    enable = true;
    inherit botName;
    user = dbName;
    listenAddress = "0.0.0.0";
    port = 5566;
    openFirewall = true;

    # Wires DASHBOARD_PUBLIC_URL, DASHBOARD_CORS_ORIGIN,
    # OAUTH_REDIRECT_URI (https://bot.itsjaylen.com/api/oauth/callback),
    # HELP_BASE_URL, and SHORT_BASE_URL.
    publicUrl = "https://bot.itsjaylen.com";

    environmentFile = config.sops.secrets."aglaea/env".path;
    logLevel = "info";
    serveDashboard = true;
    metricsPublic = true;

    twitch = {
      username = "icyjaylenn";
      clientId = "b8b5zrnlullbayfnsfyd5fxexuphzp";
      owner = "icyjaylenn";
      baseChannel = "icyjaylenn";
      channels = [ "icyjaylenn" ];
      useMe = true;
    };

    # Connect to the existing shared PostgreSQL 16 instance (hosts/server/services/data/postgresql.nix)
    # over Unix socket with peer auth (no separate Postgres server).
    database = {
      createLocally = false;
      url = "host=/run/postgresql user=${dbName} dbname=${dbName} sslmode=disable";
    };

    # Reuse shared local Redis instance (`redis-main`) on DB 3
    # (Immich = DB 0, AIOMetadata = DB 1, AIOStreams = DB 2, Aglaea = DB 3).
    redis = {
      enable = true;
      createLocally = false;
      url = "redis://127.0.0.1:6379/3";
    };

    integrations = {
      allowedHosts = [
        "127.0.0.1:8026"
        "192.168.50.188:8026"
      ];
      rustlogUrl = "http://127.0.0.1:8025";
    };

    extraEnvironment = {
      RUSTLOG_AUTO_SYNC = "true";
      RUSTLOG_REMOVE_ON_PART = "false";
    };

    memoryMax = "1G";
  };

  # Ensure Aglaea waits for postgresql-setup (postgresql.target) and shared redis-main,
  # and prefers starting after local rustlog without hard-failing if rustlog restarts.
  systemd.services.aglaea = {
    after = [
      "postgresql.target"
      "redis-main.service"
      "rustlog.service"
    ];
    requires = [
      "postgresql.target"
      "redis-main.service"
    ];
    wants = [ "rustlog.service" ];
  };
}
