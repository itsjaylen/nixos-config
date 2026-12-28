{
  config,
  inputs,
  pkgs,
  username,
  ...
}:
{
  imports = [
    inputs.sops-nix.nixosModules.sops
  ];

  environment.systemPackages = with pkgs; [
    sops
    age
    ssh-to-age
  ];

  sops = {
    defaultSopsFile = ../../../secrets/common.yaml;
    defaultSopsFormat = "yaml";

    age = {
      sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
      generateKey = true;
    };

    # Common user secrets deployed across all hosts.
    # Host- and service-specific secrets are declared in their respective modules.
    secrets = {
      "github_ssh_key" = {
        owner = username;
        group = "users";
        path = "/home/${username}/.ssh/id_ed25519";
        mode = "0600";
      };

      "gitea_token" = {
        owner = username;
        group = "users";
      };
    };

    # Declarative ~/.netrc for private Gitea repos (`git.itsjaylen.com`) so both
    # `tack update` and Nix (`nix.settings.netrc-file`) authenticate automatically.
    templates."gitea-netrc" = {
      owner = username;
      group = "users";
      path = "/home/${username}/.netrc";
      mode = "0400";
      content = ''
        machine git.itsjaylen.com
        login itsjaylen
        password ${config.sops.placeholder.gitea_token}
      '';
    };
  };

  nix.settings.netrc-file = config.sops.templates."gitea-netrc".path;

  system.activationScripts.ensureSshDir = ''
    install -d -m 700 -o ${username} -g users /home/${username}/.ssh
  '';
}
