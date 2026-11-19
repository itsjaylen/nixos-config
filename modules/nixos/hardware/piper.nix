{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.custom.hardware.piper;
in
{
  options.custom.hardware.piper = {
    enable = lib.mkEnableOption "ratbagd and Piper mouse configuration GUI";
  };

  config = lib.mkIf cfg.enable {
    services.ratbagd.enable = true;
    environment.systemPackages = with pkgs; [ piper ];
  };
}
