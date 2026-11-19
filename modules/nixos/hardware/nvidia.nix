{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.custom.hardware.nvidia;
in
{
  options.custom.hardware.nvidia = {
    enable = lib.mkEnableOption "NVIDIA GPU support";

    cuda.enable = lib.mkEnableOption "CUDA toolkit and NVIDIA container toolkit for GPU compute workloads";
  };

  config = lib.mkIf cfg.enable {
    hardware.graphics = {
      enable = true;
      enable32Bit = true;
    };

    services.xserver.videoDrivers = [ "nvidia" ];

    hardware.nvidia = {
      modesetting.enable = true;
      powerManagement.enable = false;
      powerManagement.finegrained = false;
      open = true;
      nvidiaSettings = true;
      # Default: stock package for the host's kernel.
      # Hosts may override this with a custom mkDriver build.
      package = lib.mkDefault config.boot.kernelPackages.nvidiaPackages.stable;
    };

    custom.user.extraGroups = lib.mkIf cfg.cuda.enable [
      "video"
      "render"
    ];

    environment.systemPackages = lib.mkIf cfg.cuda.enable (
      with pkgs;
      [
        cudaPackages.cudatoolkit
        nvidia-container-toolkit
      ]
    );
  };
}
