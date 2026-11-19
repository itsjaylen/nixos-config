{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.custom.desktop.gaming;
in
{
  options.custom.desktop.gaming = {
    enable = lib.mkEnableOption "Steam (Millennium), Gamescope, and GameMode";
  };

  config = lib.mkIf cfg.enable {
    nixpkgs.overlays = [
      inputs.millennium.overlays.default
    ];

    programs = {
      steam = {
        enable = true;
        package = pkgs.millennium-steam;
        gamescopeSession.enable = true;
        extraCompatPackages = [ pkgs.proton-ge-bin ];
      };

      gamescope = {
        enable = true;
        capSysNice = true;
        args = [
          "--rt"
          "--expose-wayland"
        ];
      };

      gamemode = {
        enable = true;
        enableRenice = true;
        settings = {
          general = {
            softrealtime = "auto";
            renice = 10;
          };
          custom = {
            start = "${pkgs.libnotify}/bin/notify-send 'GameMode' 'Started'";
            end = "${pkgs.libnotify}/bin/notify-send 'GameMode' 'Ended'";
          };
        };
      };
    };
  };
}
