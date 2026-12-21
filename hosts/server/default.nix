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

      # Isolated AirVPN confinement + exit-node routing on server
      # (host routing, K3s, NetBird, Tailscale, AdGuard, SSH remain untouched).
      # Confine any service or OCI container directly via:
      #   systemd.services.<name>.vpnConfinement.enable = true;
      #   virtualisation.oci-containers.containers.<name>.vpnConfinement.enable = true;
      airvpn = {
        enable = true;
        # Keep server on the US pool (disjoint from desktop/laptop on ca3) so
        # workstations can never land on the same AirVPN server and steal port 16187.
        endpoint = "us3.vpn.airdns.org:1637";
        serverPublicKey = "PyLCXAQT8KkM4T+dUsOQfn+Ub3pGxfGlxkIApuig+hk=";
        ipv4Address = "10.173.203.68/32";
        fullTunnel.enable = false;
        inboundForwards = [
          {
            # Simple Voice Chat (Paper 26.4): udpvoice.airdns.org:16187 -> host UDP 24454
            from = 16187;
            to = 24454;
            protocol = "udp";
          }
        ];
        exitNode = {
          enable = true; # Toggle with `airvpn exit-node on|off|toggle`
          autoStart = false;
          interfaces = [
            "tailscale0"
            "wt0"
          ];
        };
      };
    };
  };
}
