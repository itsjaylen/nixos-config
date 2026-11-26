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
        extraUpFlags = [ "--ssh" ];
        extraSetFlags = [ "--accept-dns=false" ];
      };

      k3s = {
        enable = true;
        role = "server";
        flannelNetworking = true;
      };

      # Optional: Isolated AirVPN confinement for server services/containers that must never
      # leak the server's real IP (host routing, K3s, NetBird, Tailscale, AdGuard, SSH remain untouched).
      # Add `airvpn/server/{private_key,preshared_key}` to `secrets/server/airvpn.yaml` before enabling.
      # airvpn = {
      #   enable = true;
      #   endpoint = "us3.vpn.airdns.org:1637";
      #   serverPublicKey = "";
      #   ipv4Address = ""; # e.g. "10.128.x.y/32"
      #   ipv6Address = null;
      #   fullTunnel.enable = false; # Keep server host traffic untouched
      #   forwardedPorts = [ ]; # AirVPN forwarded ports for public-facing confined services
      #   confinement = {
      #     services = [ ]; # Systemd services to lock inside the AirVPN namespace
      #     ociContainers = [ ]; # Podman OCI containers to lock inside the AirVPN namespace
      #     portMappings = [ ]; # Local host/LAN access to confined service WebUIs/APIs
      #   };
      # };
    };
  };
}
