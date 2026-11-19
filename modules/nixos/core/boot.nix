{
  config,
  inputs,
  lib,
  ...
}:
let
  cfg = config.custom.boot;
in
{
  imports = [
    inputs.winchain.nixosModules.default
  ];

  options.custom.boot = {
    loader = lib.mkOption {
      type = lib.types.enum [
        "systemd-boot"
        "grub"
      ];
      default = "systemd-boot";
      description = "Bootloader to use for this host.";
    };

    grubDevice = lib.mkOption {
      type = lib.types.str;
      default = "/dev/sda";
      description = "Target device for GRUB when custom.boot.loader is set to \"grub\".";
    };

    tmpOnTmpfs = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Mount /tmp on tmpfs.";
    };

    winchain = {
      enable = lib.mkEnableOption "Windows chainloading via systemd-boot winchain";

      partuuid = lib.mkOption {
        type = lib.types.str;
        default = "";
        description = "EFI partition PARTUUID for Windows chainloading.";
      };
    };
  };

  config = {
    boot = {
      loader = lib.mkMerge [
        (lib.mkIf (cfg.loader == "systemd-boot") {
          systemd-boot = {
            enable = true;
            configurationLimit = 10;
            winchain = lib.mkIf cfg.winchain.enable {
              enable = true;
              inherit (cfg.winchain) partuuid;
            };
          };
          efi.canTouchEfiVariables = true;
        })
        (lib.mkIf (cfg.loader == "grub") {
          grub = {
            enable = true;
            device = cfg.grubDevice;
            useOSProber = false;
          };
          systemd-boot.enable = false;
          efi.canTouchEfiVariables = false;
        })
      ];

      supportedFilesystems = [ "ntfs" ];

      tmp = {
        useTmpfs = cfg.tmpOnTmpfs;
        tmpfsSize = "50%";
      };
    };

    zramSwap = {
      enable = true;
      memoryPercent = 50;
      priority = 100;
    };
  };
}
