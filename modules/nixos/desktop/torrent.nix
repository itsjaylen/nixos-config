{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.custom.desktop.torrent;
  airvpn = config.custom.services.airvpn;

  injectPassword = pkgs.writeScript "qbittorrent-set-password" ''
    #!${pkgs.python3}/bin/python3
    import base64
    import hashlib
    import os
    from pathlib import Path

    conf_path = Path("/var/lib/qBittorrent/qBittorrent/config/qBittorrent.conf")
    secret_path = Path(${builtins.toJSON config.sops.secrets.qbittorrent_password.path})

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
  options.custom.desktop.torrent = {
    enable = lib.mkEnableOption "qBittorrent confined to AirVPN";

    webuiPort = lib.mkOption {
      type = lib.types.port;
      default = 9090;
      description = "Port for the qBittorrent WebUI (proxied to 127.0.0.1 from the AirVPN namespace).";
    };

    webuiUsername = lib.mkOption {
      type = lib.types.str;
      default = "admin";
      description = "Username for the qBittorrent WebUI.";
    };

    forwardedPort = lib.mkOption {
      type = lib.types.nullOr lib.types.port;
      default = null;
      example = 25123;
      description = "Optional AirVPN forwarded port for incoming BitTorrent connections (auto-opens on AirVPN and sets qBittorrent Session.Port).";
    };
  };

  # Guarded on `airvpn.enable` so qBittorrent never starts unprotected outside the VPN.
  config = lib.mkIf (cfg.enable && airvpn.enable) {
    sops.secrets.qbittorrent_password = {
      sopsFile = ../../../secrets/workstation.yaml;
      owner = "qbittorrent";
      group = "qbittorrent";
      mode = "0400";
    };

    custom.services.airvpn = {
      forwardedPorts = lib.optional (cfg.forwardedPort != null) cfg.forwardedPort;

      confinement = {
        services = [ "qbittorrent" ];
        portMappings = [
          {
            from = cfg.webuiPort;
            to = cfg.webuiPort;
            listenAddress = "127.0.0.1";
            protocol = "tcp";
          }
        ];
      };
    };

    services.qbittorrent = {
      enable = true;
      openFirewall = false;
      inherit (cfg) webuiPort;

      serverConfig = {
        Preferences = {
          Connection = {
            Interface = airvpn.interface;
            InterfaceName = airvpn.interface;
          };
          WebUI = {
            Username = cfg.webuiUsername;
          };
        };
        BitTorrent = lib.mkIf (cfg.forwardedPort != null) {
          Session = {
            Port = cfg.forwardedPort;
          };
        };
        LegalNotice = {
          Accepted = true;
        };
      };
    };

    # Hash SOPS `qbittorrent_password` into qBittorrent's PBKDF2 format after NixOS writes qBittorrent.conf
    systemd.services.qbittorrent.serviceConfig.ExecStartPre = lib.mkAfter [
      "${injectPassword}"
    ];
  };
}
