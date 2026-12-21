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

    services.airvpn = {
      enable = true;
      # Disjoint regional pool from server (us3) so laptop never collides with server's AirVPN port forwards.
      endpoint = "ca3.vpn.airdns.org:1637";
      serverPublicKey = "PyLCXAQT8KkM4T+dUsOQfn+Ub3pGxfGlxkIApuig+hk=";
      ipv4Address = "10.184.54.126/32";
      fullTunnel = {
        enable = true; # Toggle with `airvpn up|down|toggle`
        autoStart = false;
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
