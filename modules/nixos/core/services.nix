{ lib, ... }:
{
  services = {
    fstrim.enable = true;
    fwupd.enable = true;
    dbus.enable = true;
    bootvine.enable = true;

    logind.settings.Login = {
      HandlePowerKey = "ignore";
      HandleLidSwitchDocked = "ignore";
    };

    openssh = {
      enable = true;
      settings = {
        PermitRootLogin = lib.mkDefault "no";
        PasswordAuthentication = lib.mkDefault true;
        KbdInteractiveAuthentication = lib.mkDefault false;
      };
    };
  };
}
