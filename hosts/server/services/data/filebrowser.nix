{
  config,
  pkgs,
  username,
  ...
}:
let
  appSecrets = ../../../../secrets/server/apps.yaml;
  dbPath = "/var/lib/filebrowser/database.db";
  rootDir = "/srv/files";
  fbBin = "${config.services.filebrowser.package}/bin/filebrowser";

  syncAdminScript = pkgs.writeShellScript "filebrowser-sync-admin" ''
    set -euo pipefail

    PASS="$(cat "$CREDENTIALS_DIRECTORY/admin_password")"

    if [ ! -f "${dbPath}" ]; then
      "${fbBin}" -d "${dbPath}" config init \
        --address "0.0.0.0" \
        --port 8085 \
        --root "${rootDir}"
    fi

    if ! "${fbBin}" -d "${dbPath}" users update "${username}" --password "$PASS" --perm.admin >/dev/null 2>&1; then
      "${fbBin}" -d "${dbPath}" users add "${username}" "$PASS" --perm.admin
    fi
  '';
in
{
  sops.secrets."filebrowser/admin_password" = {
    sopsFile = appSecrets;
    owner = "root";
    mode = "0400";
    restartUnits = [ "filebrowser.service" ];
  };

  services.filebrowser = {
    enable = true;
    openFirewall = true;

    settings = {
      address = "0.0.0.0";
      port = 8085;
      root = rootDir;
      database = dbPath;
    };
  };

  systemd.services.filebrowser.serviceConfig = {
    LoadCredential = [
      "admin_password:${config.sops.secrets."filebrowser/admin_password".path}"
    ];
    ExecStartPre = [ "${syncAdminScript}" ];
    ReadWritePaths = [ rootDir ];
  };

  systemd.tmpfiles.rules = [
    "d ${rootDir} 0775 filebrowser users -"
  ];
}
