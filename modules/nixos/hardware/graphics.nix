{ config, lib, ... }:
let
  cfg = config.custom.hardware.graphics;
in
{
  options.custom.hardware.graphics = {
    enable = lib.mkEnableOption "GPU graphics acceleration (32-bit + redistributable firmware)";
  };

  config = lib.mkIf cfg.enable {
    hardware = {
      graphics = {
        enable = true;
        enable32Bit = true;
      };
      enableRedistributableFirmware = true;
    };
  };
}
