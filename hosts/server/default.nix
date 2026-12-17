{ inputs, ... }:
{
  imports = [
    ./hardware-configuration.nix
    ./services
    inputs.bootvine.nixosModules.default
    inputs.microvm.nixosModules.host
  ];

  custom = {
    profiles.server.enable = true;

    user.extraGroups = [ "minecraft" ];

    services = {
      syncthing.enable = true;

      netbird.disableDns = true;

      tailscale = {
        useRoutingFeatures = "server";
        extraUpFlags = [
          "--ssh"
          "--advertise-exit-node"
        ];
        extraSetFlags = [
          "--accept-dns=false"
          "--advertise-exit-node"
        ];
      };

      k3s = {
        enable = true;
        role = "server";
        flannelNetworking = true;
      };

      # Tier-2 ncps pull-through binary cache & fallback remote builder (behind compute).
      nixCache = {
        server.enable = true;
        builder.server.enable = true;
      };

      # Optional: Isolated AirVPN confinement + exit-node routing on server
      # (host routing, K3s, NetBird, Tailscale, AdGuard, SSH remain untouched).
      # Add `airvpn/server/{private_key,preshared_key}` to `secrets/server/airvpn.yaml` before enabling.
      airvpn = {
        enable = true;
        endpoint = "america3.vpn.airdns.org:1637";
        serverPublicKey = "PyLCXAQT8KkM4T+dUsOQfn+Ub3pGxfGlxkIApuig+hk=";
        ipv4Address = "10.173.203.68/32"; # e.g. "10.128.x.y/32"
        ipv6Address = null;
        fullTunnel.enable = false; # Keep server host traffic untouched
        forwardedPorts = [ ]; # AirVPN forwarded ports for public-facing confined services
        inboundForwards = [
          {
            # Simple Voice Chat (Paper 26.4): udpvoice.airdns.org:16187 -> host UDP 24454
            from = 16187;
            to = 24454;
            protocol = "udp";
          }
        ];
        confinement = {
          services = [ ]; # Systemd services to lock inside the AirVPN namespace
          ociContainers = [ ]; # Podman OCI containers to lock inside the AirVPN namespace
          portMappings = [ ]; # Local host/LAN access to confined service WebUIs/APIs
        };
        exitNode = {
          enable = true; # Enables `airvpn exit-node on|off|toggle` for Tailscale/NetBird exit clients
          autoStart = false; # true = always route exit-node clients via AirVPN; false = home WAN until toggled on
          interfaces = [ "tailscale0" "wt0" ];
          bypassLan = true;
          killswitch = true;
        };
      };
    };
  };
}
