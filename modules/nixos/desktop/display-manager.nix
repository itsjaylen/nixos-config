{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.custom.desktop.displayManager;
in
{
  options.custom.desktop.displayManager = {
    enable = lib.mkEnableOption "SDDM Qt6 Wayland display manager and input configuration";
  };

  config = lib.mkIf cfg.enable {
    services.xserver.enable = true;

    services.displayManager = {
      sddm = {
        enable = true;
        wayland.enable = true;
        package = pkgs.kdePackages.sddm; # Qt6 SDDM
      };

      defaultSession = "niri";
    };

    environment.systemPackages = with pkgs; [
      # Required for Wayland + QEMU rendering under Qt6 SDDM
      kdePackages.qtdeclarative
      kdePackages.qtsvg
      kdePackages.layer-shell-qt
    ];

    services.libinput.enable = true;
    systemd.settings.Manager.DefaultTimeoutStopSec = "10s";
  };
}
