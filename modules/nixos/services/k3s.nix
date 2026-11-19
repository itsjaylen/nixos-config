{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.custom.services.k3s;
in
{
  options.custom.services.k3s = {
    enable = lib.mkEnableOption "K3s Kubernetes cluster node";

    role = lib.mkOption {
      type = lib.types.enum [
        "server"
        "agent"
      ];
      default = "agent";
      description = "K3s node role (server or agent).";
    };

    serverAddr = lib.mkOption {
      type = lib.types.str;
      default = "https://192.168.50.188:6443";
      description = "Control plane URL for K3s agent nodes.";
    };

    extraFlags = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Additional flags passed to k3s.";
    };

    flannelNetworking = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Configure Flannel CNI trusted interfaces, forwarding rules, and loose reverse-path filtering.";
    };

    extraPackages = lib.mkEnableOption "kubectl and cri-tools system packages";
  };

  config = lib.mkIf cfg.enable {
    sops.secrets."k3s/node-token" = lib.mkIf (cfg.role == "agent") {
      sopsFile = ../../../secrets/k3s.yaml;
    };

    services.k3s = {
      enable = true;
      inherit (cfg) role;
      serverAddr = lib.mkIf (cfg.role == "agent") cfg.serverAddr;
      tokenFile = lib.mkIf (cfg.role == "agent") config.sops.secrets."k3s/node-token".path;
      extraFlags =
        (lib.optionals (cfg.role == "server") [
          "--write-kubeconfig-mode=640"
          "--write-kubeconfig-group=k3sconfig"
        ])
        ++ cfg.extraFlags;
    };

    users.groups.k3sconfig = lib.mkIf (cfg.role == "server") { };
    custom.user.extraGroups = lib.mkIf (cfg.role == "server") [ "k3sconfig" ];

    environment.sessionVariables = lib.mkIf (cfg.role == "server") {
      KUBECONFIG = "/etc/rancher/k3s/k3s.yaml";
    };

    environment.systemPackages = lib.mkIf cfg.extraPackages (
      with pkgs;
      [
        kubectl
        cri-tools
      ]
    );

    networking.firewall = {
      allowedTCPPorts =
        (lib.optionals (cfg.role == "server") [ 6443 ]) ++ (lib.optionals (cfg.role == "agent") [ 10250 ]);
      allowedUDPPorts = [ 8472 ]; # Flannel VXLAN

      trustedInterfaces = lib.mkIf cfg.flannelNetworking [
        "cni0"
        "flannel.1"
      ];

      extraForwardRules = lib.mkIf cfg.flannelNetworking ''
        iifname "flannel.1" accept
        oifname "flannel.1" accept
        iifname "cni0" accept
        oifname "cni0" accept
        ip saddr 10.42.0.0/16 accept
        ip daddr 10.42.0.0/16 accept
        ip saddr 10.43.0.0/16 accept
        ip daddr 10.43.0.0/16 accept
      '';

      checkReversePath = lib.mkIf cfg.flannelNetworking "loose";
    };
  };
}
