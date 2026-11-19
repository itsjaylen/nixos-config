{ config, lib, ... }:
let
  cfg = config.custom.desktop.torrent;
in
{
  options.custom.desktop.torrent = {
    enable = lib.mkEnableOption "qBittorrent over Cloudflare WARP";
  };

  config = lib.mkIf cfg.enable {
    services.cloudflare-warp.enable = true;

    sops.secrets.qbittorrent_password = {
      sopsFile = ../../../secrets/workstation.yaml;
      owner = "qbittorrent";
      group = "qbittorrent";
      mode = "0400";
    };

    services.qbittorrent = {
      enable = true;
      openFirewall = false;
      webuiPort = 9090;

      serverConfig = {
        Preferences = {
          Connection = {
            Interface = "CloudflareWARP";
          };
          WebUI = {
            PasswordFile = config.sops.secrets.qbittorrent_password.path;
          };
        };
        LegalNotice = {
          Accepted = true;
        };
      };
    };
  };
}
