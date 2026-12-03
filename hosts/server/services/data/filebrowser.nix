{
  config,
  lib,
  pkgs,
  username,
  ...
}:
let
  appSecrets = ../../../../secrets/server/apps.yaml;
  rootDir = "/srv/files";
  port = 8085;
  pkg = pkgs.filebrowser-quantum;
  isV2 = lib.versionAtLeast pkg.version "2.0.0";
in
{
  sops.secrets."filebrowser/admin_password" = {
    sopsFile = appSecrets;
    owner = "root";
    mode = "0400";
  };

  sops.templates."filebrowser-quantum-config.yaml" = {
    owner = "root";
    mode = "0400";
    content =
      if isV2 then
        ''
          http:
            port: ${toString port}
            listen: "0.0.0.0"
            baseURL: "/"

          server:
            database:
              path: "/var/lib/filebrowser-quantum/filebrowser.sqlite"
            cacheDir: "/var/cache/filebrowser-quantum"
            sources:
              - path: "${rootDir}"
                name: "Files"
                config:
                  defaultEnabled: true

          auth:
            adminUsername: "${username}"
            adminPassword: "${config.sops.placeholder."filebrowser/admin_password"}"
            methods:
              password:
                enabled: true
                signup: false
        ''
      else
        ''
          server:
            port: ${toString port}
            baseURL: "/"
            database: "/var/lib/filebrowser-quantum/database.db"
            cacheDir: "/var/cache/filebrowser-quantum"
            sources:
              - path: "${rootDir}"
                name: "Files"
                config:
                  defaultEnabled: true

          auth:
            adminUsername: "${username}"
            adminPassword: "${config.sops.placeholder."filebrowser/admin_password"}"
            methods:
              password:
                enabled: true
                signup: false
        '';
  };

  users.users.filebrowser = {
    isSystemUser = true;
    group = "filebrowser";
    extraGroups = [ "users" ];
  };
  users.groups.filebrowser = { };

  systemd.services.filebrowser = {
    description = "FileBrowser Quantum Web File Manager";
    wantedBy = [ "multi-user.target" ];
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];

    path = [ pkgs.ffmpeg ];

    restartTriggers = [
      config.sops.templates."filebrowser-quantum-config.yaml".path
    ];

    serviceConfig = {
      Type = "simple";
      User = "filebrowser";
      Group = "filebrowser";
      ExecStart = "${lib.getExe pkg} -c \${CREDENTIALS_DIRECTORY}/config.yaml";
      StateDirectory = "filebrowser-quantum";
      CacheDirectory = "filebrowser-quantum";
      LoadCredential = "config.yaml:${config.sops.templates."filebrowser-quantum-config.yaml".path}";
      Restart = "always";
      RestartSec = "5s";

      ProtectSystem = "strict";
      ProtectHome = true;
      NoNewPrivileges = true;
      PrivateTmp = true;
      ReadWritePaths = [ rootDir ];
    };
  };

  systemd.tmpfiles.rules = [
    "d ${rootDir} 0775 filebrowser users -"
  ];

  networking.firewall.allowedTCPPorts = [ port ];
}
