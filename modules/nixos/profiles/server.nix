{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.custom.profiles.server;
in
{
  options.custom.profiles.server = {
    enable = lib.mkEnableOption "Headless server profile (latest kernel, SSH access, linger, Prometheus node exporter, admin CLI tools)";
  };

  config = lib.mkIf cfg.enable {
    boot.kernelPackages = lib.mkDefault pkgs.linuxPackages_latest;

    # Headless/cluster nodes keep /tmp on disk rather than consuming RAM.
    custom.boot.tmpOnTmpfs = lib.mkDefault false;

    custom.user = {
      linger = lib.mkDefault true;
      sshAuthorizedKeys = lib.mkDefault [
        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPCHsjBvdZ7/oqWa0YK1dD6NLSgr1d+eJk9YnrD3tAGj bossjaylen145@gmail.com"
      ];
    };

    services.openssh.settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
    };

    # Expose Prometheus node metrics on all non-workstation hosts (server, k3s-agent, compute).
    custom.services.monitoring.nodeExporter = {
      enable = lib.mkDefault true;
      port = lib.mkDefault 9100;
      listenAddress = lib.mkDefault "0.0.0.0";
      openFirewall = lib.mkDefault true;
      enabledCollectors = lib.mkDefault [
        "systemd"
        "processes"
      ];
    };

    networking.firewall.allowedTCPPorts = [
      80
      443
    ];

    environment.systemPackages = with pkgs; [
      tmux
      jq
      htop
      btop
      fastfetch
      fluxcd
    ];
  };
}
