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

      netbird = {
        disableDns = true;
        useRoutingFeatures = "server";
      };

      tailscale = {
        extraUpFlags = [ "--ssh" ];
        extraSetFlags = [ "--accept-dns=false" ];
      };

      k3s = {
        enable = true;
        role = "server";
        flannelNetworking = true;
      };
    };
  };
}
