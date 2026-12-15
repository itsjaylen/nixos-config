{
  config,
  inputs,
  lib,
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

  options.custom.user.homeManager.enable =
    lib.mkEnableOption "Home Manager configuration for the primary user";

  config.home-manager = lib.mkIf cfg.homeManager.enable {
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
}
