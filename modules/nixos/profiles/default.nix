{ lib, ... }:
{
  imports = [
    ./server.nix
  ];

  # Declared globally so shared service modules (e.g. netbird, airvpn) can inspect
  # `config.custom.profiles.workstation.enable` without importing workstation-only
  # modules (chaotic-nyx, desktop stack, Home Manager) on headless servers.
  options.custom.profiles.workstation.enable =
    lib.mkEnableOption "Workstation profile (Wayland/Niri desktop, audio, gaming, virtualization, Home Manager)";
}
