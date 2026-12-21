{
  config,
  lib,
  pkgs,
  ...
}:
let
  airvpn = config.custom.services.airvpn;
  appSecrets = ../../../../secrets/server/apps.yaml;
  webuiPort = 8090;
  downloadDir = "/srv/files/torrents";
  # Optional: set an AirVPN forwarded port for active BitTorrent seeding
  forwardedPort = null;

  injectPassword = pkgs.writeScript "qbittorrent-set-password" ''
    #!${pkgs.python3}/bin/python3
    import base64
    import hashlib
    import os
    from pathlib import Path

    conf_path = Path("/var/lib/qBittorrent/qBittorrent/config/qBittorrent.conf")
    secret_path = Path(${builtins.toJSON config.sops.secrets."qbittorrent/password".path})

    password = secret_path.read_text(encoding="utf-8").rstrip("\r\n")
    salt = os.urandom(16)
    dk = hashlib.pbkdf2_hmac("sha512", password.encode("utf-8"), salt, 100000, dklen=64)
    pbkdf2_val = f'@ByteArray({base64.b64encode(salt).decode()}:{base64.b64encode(dk).decode()})'

    lines = conf_path.read_text(encoding="utf-8").splitlines()
    out = []
    inserted = False
    for line in lines:
        if line.startswith(r"WebUI\Password_PBKDF2="):
            continue
        out.append(line)
        if line.strip() == "[Preferences]" and not inserted:
            out.append(f'WebUI\\Password_PBKDF2="{pbkdf2_val}"')
            inserted = True

    if not inserted:
        out.append("[Preferences]")
        out.append(f'WebUI\\Password_PBKDF2="{pbkdf2_val}"')

    conf_path.write_text("\n".join(out) + "\n", encoding="utf-8")
  '';
in
{
  # Guarded on `airvpn.enable` so qBittorrent never starts unprotected outside the VPN.
  config = lib.mkIf airvpn.enable {
    sops.secrets."qbittorrent/password" = {
      sopsFile = appSecrets;
      owner = "qbittorrent";
      group = "qbittorrent";
      mode = "0400";
    };

    # Share downloaded files cleanly with FileBrowser (/srv/files)
    users.users.qbittorrent.extraGroups = [ "users" ];

    systemd.tmpfiles.rules = [
      "d ${downloadDir} 2775 qbittorrent users -"
    ];

    services.qbittorrent = {
      enable = true;
      openFirewall = false;
      inherit webuiPort;

      serverConfig = {
        Preferences = {
          Connection = {
            Interface = airvpn.interface;
            InterfaceName = airvpn.interface;
          };
          WebUI = {
            Username = "admin";
            HostHeaderValidation = false;
            ReverseProxySupportEnabled = true;
            TrustedReverseProxiesList = "127.0.0.1;10.200.200.0/30;192.168.50.0/24;10.42.0.0/16";
          };
        };
        BitTorrent = {
          Session = {
            DefaultSavePath = downloadDir;
          }
          // lib.optionalAttrs (forwardedPort != null) {
            Port = forwardedPort;
          };
        };
        LegalNotice = {
          Accepted = true;
        };
      };
    };

    systemd.services.qbittorrent = {
      vpnConfinement = {
        enable = true;
        forwardedPorts = lib.optional (forwardedPort != null) forwardedPort;
        portMappings = [
          {
            from = webuiPort;
            listenAddress = "0.0.0.0";
            openFirewall = true;
          }
        ];
      };

      serviceConfig = {
        UMask = "0002";
        # Hash SOPS `qbittorrent/password` into qBittorrent's PBKDF2 format after NixOS writes qBittorrent.conf
        ExecStartPre = lib.mkAfter [
          "${injectPassword}"
        ];
      };
    };
  };
}
