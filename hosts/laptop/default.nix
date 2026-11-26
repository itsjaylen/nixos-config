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

    # Flip `enable = true` after adding `airvpn/laptop/{private_key,preshared_key}` to
    # `secrets/workstation.yaml` and pasting your AirVPN WireGuard values below.
    # Use a separate AirVPN device keypair from desktop so both can connect simultaneously.
    services.airvpn = {
      enable = true;
      endpoint = "america3.vpn.airdns.org:1637";
      serverPublicKey = "zgxQkIOoq1xzi0mjKduzrF8fWt1QdmvQDFH3SI5McSk=";
      ipv4Address = "10.184.54.126/32"; # e.g. "10.128.x.y/32"
      ipv6Address = null; # e.g. "fd7d:76ee:e68f:a993::xxxx/128"
      # dns = [ "10.128.0.1" "fd7d:76ee:e68f:a993::1" ];

      fullTunnel = {
        enable = true;
        autoStart = false; # Toggle on/off anytime with `airvpn up` / `airvpn down` / `airvpn toggle`
        routingMode = "full";
        killswitch = true;
        manageDns = true;
        bypassLan = true;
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
