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

    hardware.nvidia.enable = true;

    services = {
      # Desktop is faster locally than compute; keep the LAN ncps binary cache
      # enabled but build source derivations locally.
      nixCache.builder.client.enable = false;

      # Flip `enable = true` after adding `airvpn/desktop/{private_key,preshared_key}` to
      # `secrets/workstation.yaml` and pasting your AirVPN WireGuard values below.
      airvpn = {
        enable = true;
        endpoint = "america3.vpn.airdns.org:1637";
        serverPublicKey = "PyLCXAQT8KkM4T+dUsOQfn+Ub3pGxfGlxkIApuig+hk=";
        ipv4Address = "10.173.102.139/32"; # e.g. "10.128.x.y/32"
        ipv6Address = null; # e.g. "fd7d:76ee:e68f:a993::xxxx/128"
        # dns = [ "10.128.0.1" "fd7d:76ee:e68f:a993::1" ];

        fullTunnel = {
          enable = true;
          autoStart = false; # Toggle on/off anytime with `airvpn up` / `airvpn down` / `airvpn toggle`
          routingMode = "full"; # "full" (bypass with `airvpn-bypass` / bypassCidrs) or "split" (only includeCidrs)
          killswitch = true;
          manageDns = true; # Set false to keep local AdGuard Home DNS
          bypassLan = true;
          # bypassCidrs = [ ];
          # bypassUsers = [ ];
          # bypassTcpPorts = [ ];
          # bypassUdpPorts = [ ];
        };
      };
    };

    # Optional: set an AirVPN forwarded port for active BitTorrent seeding
    # desktop.torrent.forwardedPort = 25123;
  };

  powerManagement.cpuFreqGovernor = "performance";
}
