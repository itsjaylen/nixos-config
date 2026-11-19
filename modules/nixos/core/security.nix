{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.custom.security;
in
{
  options.custom.security = {
    kwallet.enable = lib.mkEnableOption "KWallet PAM integration and packages";
  };

  config = {
    security = {
      rtkit.enable = true;
      sudo.enable = true;

      pam.services = lib.mkIf cfg.kwallet.enable {
        login.kwallet.enable = true;
        swaylock.kwallet.enable = true;
      };
    };

    environment.systemPackages = lib.mkIf cfg.kwallet.enable (
      with pkgs;
      [
        kdePackages.kwallet
        kdePackages.kwalletmanager
        kdePackages.kwallet-pam
      ]
    );
  };
}
