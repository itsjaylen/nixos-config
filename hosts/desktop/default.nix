{ inputs, ... }:
{
  imports = [
    ./hardware-configuration.nix
    ./nvidia-ogkm.nix
    ./elden-ring.nix
    inputs.bootvine.nixosModules.default
  ];

  custom = {
    profiles.workstation.enable = true;

    boot.winchain = {
      enable = true;
      partuuid = "36d12ef2-c336-4656-98f2-25b3f98a7469";
    };

    hardware.nvidia.enable = true;
  };

  powerManagement.cpuFreqGovernor = "performance";
}
