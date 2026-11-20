{ config, pkgs, ... }:
{
  sops.secrets."gitea_runner_token" = {
    sopsFile = ../../../../secrets/server/infra.yaml;
  };

  services.gitea = {
    enable = true;
    appName = "Gitea";
    lfs.enable = true;

    database = {
      type = "postgres";
      user = "gitea";
      name = "gitea";
      host = "/run/postgresql";
    };

    settings = {
      server = {
        HTTP_PORT = 3000;
        HTTP_ADDR = "0.0.0.0";
        ROOT_URL = "http://git.arpa/";
        SSH_PORT = 2222;
        SSH_DOMAIN = "git.arpa";
      };
      service.DISABLE_REGISTRATION = true;
      metrics.ENABLED = true;
      actions.ENABLED = true;
    };
  };

  services.gitea-actions-runner.instances.default = {
    enable = true;
    name = "nix-server-runner";
    url = "http://127.0.0.1:3000/";
    tokenFile = config.sops.secrets.gitea_runner_token.path;
    labels = [ "ubuntu-latest:host" ];
    hostPackages = with pkgs; [
      bash
      cacert
      coreutils
      curl
      findutils
      gawk
      gcc
      git
      gnugrep
      gnused
      go
      jq
      ko
      nix
      nixos-rebuild
      nodejs
      wget
    ];

    # Allow execution inside the runner's state directory, which systemd
    # otherwise mounts noexec for DynamicUser services. Without this,
    # npm install of esbuild (and other native binaries) fails with EACCES
    # when install.js tries to spawnSync the binary to check its version.
    serviceConfig.ExecPaths = [
      "-/var/lib/gitea-runner"
      "-/var/lib/private/gitea-runner"
    ];
  };

  nix.settings.allowed-users = [ "gitea-runner" ];

  networking.firewall.allowedTCPPorts = [
    3000
    2222
  ];
}