{ config, pkgs, ... }:
let
  infraSecrets = ../../../../secrets/server/infra.yaml;
in
{
  sops.secrets = {
    "garage_s3_access_key".sopsFile = infraSecrets;
    "garage_s3_secret_key".sopsFile = infraSecrets;
    "restic_password".sopsFile = infraSecrets;
  };

  # Build environment file with S3 credentials for Restic systemd service
  sops.templates."restic-env" = {
    content = ''
      AWS_ACCESS_KEY_ID=${config.sops.placeholder.garage_s3_access_key}
      AWS_SECRET_ACCESS_KEY=${config.sops.placeholder.garage_s3_secret_key}
      RESTIC_PASSWORD=${config.sops.placeholder.restic_password}
      AWS_DEFAULT_REGION=garageland
    '';
    owner = "root";
  };

  # Install restic package system-wide for manual CLI runs
  environment.systemPackages = [ pkgs.restic ];

  programs.fish.shellAliases = {
    restic-garage = ''sudo bash -c 'set -a; source ${
      config.sops.templates."restic-env".path
    }; set +a; exec restic -r s3:http://127.0.0.1:3900/my-bucket "$@"' --'';
  };

  services.restic.backups = {
    garage-local = {
      # Initialize repo automatically if it doesn't exist
      initialize = true;

      # Point to your local Garage S3 bucket
      repository = "s3:http://127.0.0.1:3900/my-bucket";

      # Feed decrypted S3 credentials and repository password
      environmentFile = config.sops.templates."restic-env".path;

      # Dump PostgreSQL prior to snapshotting (0700 dir + 0600 dump file)
      backupPrepareCommand = ''
        umask 077
        ${pkgs.coreutils}/bin/install -d -m 0700 /var/backup/postgresql
        ${pkgs.sudo}/bin/sudo -u postgres ${pkgs.postgresql}/bin/pg_dumpall | ${pkgs.gzip}/bin/gzip > /var/backup/postgresql/dump.sql.gz
      '';

      # Remove local dump file after backup completes
      backupCleanupCommand = ''
        ${pkgs.coreutils}/bin/rm -f /var/backup/postgresql/dump.sql.gz
      '';

      # What paths/services to back up
      paths = [
        "/var/backup/postgresql"
        "/var/lib/gitea"
        "/var/lib/immich"
        "/var/lib/netbird-server"
        "/var/lib/obs-config"
        "/var/lib/private/gitea-runner"
        "/srv/minecraft"
        "/home/jaylen/nixos-config"
        "/var/lib/private/ingestgo"
        "/var/lib/aglaea"
      ];

      exclude = [
        "/var/lib/private/garage"
        "/srv/minecraft/**/backups"
        "/srv/minecraft/**/plugins/*/backups"
        "/srv/minecraft/**/plugins/Essentials*/userdata-npc-backup"
      ];

      # Backup schedule (Daily at 2:00 AM)
      timerConfig = {
        OnCalendar = "02:00";
        Persistent = true;
      };

      # Prune policy to manage storage retention
      pruneOpts = [
        "--keep-daily 7"
        "--keep-weekly 4"
        "--keep-monthly 12"
      ];
    };
  };
}
