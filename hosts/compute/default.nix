{ ... }:
{
  imports = [
    ./hardware-configuration.nix
  ];

  custom = {
    profiles.server.enable = true;

    # 1660 Super — Turing, open = true is right.
    hardware.nvidia = {
      enable = true;
      cuda.enable = true;
    };

    services = {
      k3s = {
        enable = true;
        role = "agent";
        serverAddr = "https://192.168.50.188:6443";
        flannelNetworking = true;
        extraFlags = [ "--node-label=role=small-services" ];
      };

      nixCache = {
        server.enable = true;
        builder.server.enable = true;
      };
    };
  };
}
