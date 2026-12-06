{ lib, ... }:
{
  imports = [
    ./hardware-configuration.nix
  ];

  custom = {
    profiles.server.enable = true;

    boot = {
      loader = "grub";
      grubDevice = "/dev/sda";
    };

    services.k3s = {
      enable = true;
      role = "agent";
      serverAddr = "https://192.168.50.188:6443";
      flannelNetworking = true;
      extraPackages = true;
      extraFlags = [
        "--node-label=role=small-services"
        "--kubelet-arg=system-reserved=memory=512Mi"
        "--kubelet-arg=kube-reserved=memory=256Mi"
        "--kubelet-arg=eviction-hard=memory.available<256Mi"
        "--flannel-iface=enp7s0"
      ];
    };
  };

  # Spinning 2.5" HDD: disable synchronous hardlink dedup on every store write
  # to avoid severe random-IOPS stalls; deduplicate weekly in the background instead.
  nix = {
    settings.auto-optimise-store = lib.mkForce false;
    optimise = {
      automatic = true;
      dates = [ "weekly" ];
    };
  };

  networking.firewall.allowedTCPPorts = [
    30080 # slopuploader NodePort
    30089 # homepage NodePort
  ];
}
