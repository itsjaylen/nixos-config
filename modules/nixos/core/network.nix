{ host, ... }:
{
  networking = {
    hostName = host;
    networkmanager.enable = true;

    firewall = {
      enable = true;
      allowedTCPPorts = [ 22 ];
    };
  };
}
