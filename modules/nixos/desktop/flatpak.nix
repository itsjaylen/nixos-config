{
  config,
  inputs,
  lib,
  ...
}:
let
  cfg = config.custom.desktop.flatpak;
in
{
  imports = [
    inputs.nix-flatpak.nixosModules.nix-flatpak
  ];

  options.custom.desktop.flatpak = {
    enable = lib.mkEnableOption "Flatpak support with Wayland-by-default overrides";
  };

  config = lib.mkIf cfg.enable {
    services.flatpak = {
      enable = true;
      packages = [ "com.github.tchx84.Flatseal" ];
      overrides = {
        global = {
          # Force Wayland by default
          Context.sockets = [
            "wayland"
            "!x11"
            "!fallback-x11"
          ];
        };
      };
    };
  };
}
