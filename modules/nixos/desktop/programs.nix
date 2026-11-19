{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.custom.desktop.programs;
in
{
  options.custom.desktop.programs = {
    enable = lib.mkEnableOption "core desktop programs and background services (dconf, gnupg, appimage, gvfs, udisks2)";
  };

  config = lib.mkIf cfg.enable {
    programs = {
      dconf.enable = true;

      gnupg.agent = {
        enable = true;
        enableSSHSupport = true;
      };

      appimage.enable = true;
      nix-ld.enable = true;
    };

    services = {
      gvfs.enable = true;
      udisks2.enable = true;
    };

    environment.systemPackages = with pkgs; [
      networkmanagerapplet
    ];
  };
}
