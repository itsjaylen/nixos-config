{
  config,
  inputs,
  lib,
  pkgs,
  username,
  host,
  ...
}:
let
  cfg = config.custom.user;
in
{
  imports = [
    inputs.home-manager.nixosModules.home-manager
  ];

  options.custom.user = {
    extraGroups = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Additional supplementary groups for the primary user.";
    };

    sshAuthorizedKeys = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "SSH authorized keys for the primary user.";
    };

    linger = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Enable systemd linger for the primary user.";
    };

    homeManager.enable = lib.mkEnableOption "Home Manager configuration for the primary user";
  };

  config = {
    users.users.${username} = {
      isNormalUser = true;
      description = username;
      shell = pkgs.fish;
      extraGroups = [
        "networkmanager"
        "wheel"
      ]
      ++ cfg.extraGroups;
      openssh.authorizedKeys.keys = cfg.sshAuthorizedKeys;
      inherit (cfg) linger;
    };

    programs.fish.enable = true;

    nix.settings.allowed-users = [
      username
      "@wheel"
    ];

    home-manager = lib.mkIf cfg.homeManager.enable {
      useUserPackages = true;
      useGlobalPkgs = true;
      extraSpecialArgs = {
        inherit inputs username host;
      };
      backupFileExtension = "hm-backup";

      users.${username} = {
        imports = [ ../../home ];
        home = {
          inherit username;
          homeDirectory = "/home/${username}";
          stateVersion = "26.05";
        };
        programs.home-manager.enable = true;
      };
    };
  };
}
