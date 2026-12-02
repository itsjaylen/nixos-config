_: {
  services.redis.servers.main = {
    enable = true;
    bind = "0.0.0.0";
    port = 6379;
  };
  networking.firewall.allowedTCPPorts = [ 6379 ];
}