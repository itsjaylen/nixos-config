{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.custom.hardware.laptopPower;
in
{
  options.custom.hardware.laptopPower = {
    enable = lib.mkEnableOption "laptop power management (upower, TLP / power-profiles-daemon, acpi tools)";

    maxPerformance = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Force maximum CPU/GPU performance regardless of AC/Battery state.";
    };
  };

  config = lib.mkIf cfg.enable {
    boot = {
      kernelModules = [ "acpi_call" ];
      extraModulePackages = with config.boot.kernelPackages; [ acpi_call ];
    };

    environment.systemPackages = with pkgs; [
      acpi
      brightnessctl
      cpupower-gui
      powertop
    ];

    services.power-profiles-daemon.enable = !cfg.maxPerformance;

    services.upower = {
      enable = true;
      percentageLow = 20;
      percentageCritical = 5;
      percentageAction = 3;
      criticalPowerAction = "PowerOff";
    };

    services.tlp = {
      enable = cfg.maxPerformance;
      settings = {
        CPU_ENERGY_PERF_POLICY_ON_AC = "performance";
        CPU_ENERGY_PERF_POLICY_ON_BAT = "performance";
        CPU_BOOST_ON_AC = 1;
        CPU_BOOST_ON_BAT = 1;
        CPU_HWP_DYN_BOOST_ON_AC = 1;
        CPU_HWP_DYN_BOOST_ON_BAT = 1;
        PLATFORM_PROFILE_ON_AC = "performance";
        PLATFORM_PROFILE_ON_BAT = "performance";
        INTEL_GPU_MIN_FREQ_ON_AC = 500;
        INTEL_GPU_MIN_FREQ_ON_BAT = 500;
      };
    };

    powerManagement.cpuFreqGovernor = if cfg.maxPerformance then "performance" else "powersave";
  };
}
