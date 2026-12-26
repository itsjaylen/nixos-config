{
  config,
  inputs,
  lib,
  ...
}:
let
  cfg = config.custom.hardware.arctis;
in
{
  imports = [
    inputs.arctis-sound-manager.nixosModules.default
  ];

  options.custom.hardware.arctis = {
    enable = lib.mkEnableOption "Arctis Sound Manager for SteelSeries Arctis headsets";
  };

  config = lib.mkIf cfg.enable {
    services.arctis-sound-manager.enable = true;
  };
}
