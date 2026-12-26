{ inputs, ... }:
{
  imports = [
    ./hardware-configuration.nix
    ./nvidia-ogkm.nix
    ./elden-ring.nix
    inputs.bootvine.nixosModules.default
  ];

  custom = {
    profiles.workstation.enable = true;

    boot.winchain = {
      enable = true;
      partuuid = "36d12ef2-c336-4656-98f2-25b3f98a7469";
    };

    hardware = {
      arctis.enable = true;
      nvidia.enable = true;
    };

    services = {
      # Desktop is faster locally than compute; keep the LAN ncps binary cache
      # enabled but build source derivations locally.
      nixCache.builder.client.enable = false;

      airvpn = {
        enable = true;
        # Disjoint regional pool from server (us3) so desktop never collides with server's AirVPN port forwards.
        endpoint = "ca3.vpn.airdns.org:1637";
        serverPublicKey = "PyLCXAQT8KkM4T+dUsOQfn+Ub3pGxfGlxkIApuig+hk=";
        ipv4Address = "10.173.102.139/32";
        fullTunnel = {
          enable = true; # Toggle with `airvpn up|down|toggle`
          autoStart = false;
        };
      };
    };
  };

  powerManagement.cpuFreqGovernor = "performance";
}
