{
  config,
  inputs,
  lib,
  pkgs,
  username,
  ...
}:
let
  cfg = config.custom.profiles.workstation;
in
{
  imports = [
    inputs.chaotic.nixosModules.default
    ../desktop
  ];

  config = lib.mkIf cfg.enable {
    sops.secrets."cloudflare_api_token" = {
      sopsFile = ../../../secrets/workstation.yaml;
      owner = username;
      group = "users";
      mode = "0400";
    };

    # GCC build avoids the Clang/LTO incompatibility with nvidia-open.
    boot.kernelPackages = lib.mkDefault pkgs.linuxPackages_cachyos-gcc;

    custom = {
      user.homeManager.enable = lib.mkDefault true;
      security.kwallet.enable = lib.mkDefault true;

      hardware = {
        graphics.enable = lib.mkDefault true;
        bluetooth.enable = lib.mkDefault true;
        piper.enable = lib.mkDefault true;
      };

      desktop = {
        audio.enable = lib.mkDefault true;
        displayManager.enable = lib.mkDefault true;
        fonts.enable = lib.mkDefault true;
        gaming.enable = lib.mkDefault true;
        programs.enable = lib.mkDefault true;
        torrent.enable = lib.mkDefault true;
        virtualization.enable = lib.mkDefault true;
        wayland.enable = lib.mkDefault true;
      };

      services.syncthing.enable = lib.mkDefault true;
    };
  };
}
