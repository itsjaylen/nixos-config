{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.custom.desktop.virtualization;
in
{
  options.custom.desktop.virtualization = {
    enable = lib.mkEnableOption "Docker, libvirt/QEMU/KVM, virt-manager, and SPICE support";
  };

  config = lib.mkIf cfg.enable {
    programs.virt-manager.enable = true;

    custom.user.extraGroups = [
      "libvirtd"
      "docker"
    ];

    environment.systemPackages = with pkgs; [
      virt-manager
      virt-viewer
      spice
      spice-gtk
      spice-protocol
      virtio-win
      win-spice
      adwaita-icon-theme
      dnsmasq # Required for libvirt default network DHCP/DNS
    ];

    virtualisation = {
      docker.enable = true;

      libvirtd = {
        enable = true;
        qemu = {
          package = pkgs.qemu_kvm;
          swtpm.enable = true; # Required for Windows 11 guest VMs
        };
      };

      spiceUSBRedirection.enable = true;

      vmVariant = {
        virtualisation = {
          memorySize = lib.mkDefault 8192;
          cores = lib.mkDefault 4;
        };
      };
    };

    services.spice-vdagentd.enable = true;
    networking.firewall.trustedInterfaces = [ "virbr0" ];
  };
}
