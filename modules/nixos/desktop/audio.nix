{ config, lib, ... }:
let
  cfg = config.custom.desktop.audio;
in
{
  options.custom.desktop.audio = {
    enable = lib.mkEnableOption "PipeWire audio stack (PulseAudio, WirePlumber, ALSA)";
  };

  config = lib.mkIf cfg.enable {
    services.pipewire = {
      enable = true;
      pulse.enable = true;
      wireplumber.enable = true;

      alsa = {
        enable = true;
        support32Bit = true;
      };
    };

    hardware.alsa.enablePersistence = true;
  };
}
