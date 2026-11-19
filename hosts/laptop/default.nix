{
  lib,
  pkgs,
  username,
  ...
}:
{
  imports = [
    ./hardware-configuration.nix
  ];

  custom = {
    profiles.workstation.enable = true;

    hardware = {
      nvidia.enable = false;
      laptopPower = {
        enable = true;
        maxPerformance = true;
      };
    };
  };

  services.xserver.videoDrivers = [
    "modesetting"
    "fbdev"
  ];

  boot = {
    kernelPackages = pkgs.linuxPackages_latest;
    kernelModules = [ "hid-nintendo" ];
  };

  virtualisation.vmVariant = {
    virtualisation = {
      memorySize = lib.mkForce 4096;
      cores = 4;
      graphics = true;
      qemu.options = [
        "-vga virtio"
        "-display sdl,gl=on"
      ];
    };

    services.displayManager.autoLogin = {
      enable = true;
      user = username;
    };
  };
}
