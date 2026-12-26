{
  config,
  lib,
  pkgs,
  ...
}:
let
  infraSecrets = ../../../../secrets/server/infra.yaml;
  port = 9898;
in
{
  sops.secrets = {
    "garage_s3_access_key".sopsFile = infraSecrets;
    "garage_s3_secret_key".sopsFile = infraSecrets;
    "restic_password".sopsFile = infraSecrets;
  };

  # Declarative Backrest external config pointing at the existing Garage Restic repo.
  # Scheduled backups/pruning remain managed by NixOS `services.restic.backups.garage-local`;
  # Backrest provides snapshot browsing, indexing, and file restores via its Web UI.
  sops.templates."backrest-config.json" = {
    owner = "root";
    mode = "0400";
    content = builtins.toJSON {
      instance = "server";
      repos = [
        {
          id = "garage-local";
          uri = "s3:http://127.0.0.1:3900/my-bucket";
          password = config.sops.placeholder.restic_password;
          env = [
            "AWS_ACCESS_KEY_ID=${config.sops.placeholder.garage_s3_access_key}"
            "AWS_SECRET_ACCESS_KEY=${config.sops.placeholder.garage_s3_secret_key}"
            "AWS_DEFAULT_REGION=garageland"
          ];
          autoUnlock = false;
        }
      ];
      plans = [ ];
      auth.disabled = true;
    };
  };

  users.users.backrest = {
    isSystemUser = true;
    group = "backrest";
  };
  users.groups.backrest = { };

  systemd.services.backrest = {
    description = "Backrest Web UI for Restic Backups";
    wantedBy = [ "multi-user.target" ];
    after = [
      "network-online.target"
      "garage.service"
    ];
    wants = [
      "network-online.target"
      "garage.service"
    ];

    restartTriggers = [
      config.sops.templates."backrest-config.json".path
    ];

    environment = {
      HOME = "/var/lib/backrest";
      XDG_CONFIG_HOME = "/var/lib/backrest";
      XDG_DATA_HOME = "/var/lib/backrest";
      XDG_CACHE_HOME = "/var/cache/backrest";
    };

    serviceConfig = {
      Type = "simple";
      User = "backrest";
      Group = "backrest";
      ExecStart = lib.concatStringsSep " " [
        (lib.getExe pkgs.backrest)
        "-bind-address :${toString port}"
        "-config-file /var/lib/backrest/config.json"
        "-data-dir /var/lib/backrest"
        "-external-config \${CREDENTIALS_DIRECTORY}/config.json"
        "-restic-cmd ${lib.getExe pkgs.restic}"
      ];
      StateDirectory = "backrest";
      CacheDirectory = "backrest";
      LoadCredential = "config.json:${config.sops.templates."backrest-config.json".path}";
      Restart = "always";
      RestartSec = "5s";

      ProtectSystem = "strict";
      ProtectHome = true;
      NoNewPrivileges = true;
      PrivateTmp = true;
    };
  };

  networking.firewall.allowedTCPPorts = [ port ];
}
