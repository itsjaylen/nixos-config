{ ... }:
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

  networking.firewall.allowedTCPPorts = [
    30080 # slopuploader NodePort
    30088 # glance NodePort
    30089 # homepage NodePort
  ];
}
