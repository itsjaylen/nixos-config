{ pkgs, inputs, ... }:

{
  home.packages = with pkgs; [
    niri
    awww
    grimblast
    grim
    slurp
    wl-clip-persist
    cliphist
    glib
    wayland
    direnv
    inputs.niri-session-manager.packages.${pkgs.stdenv.hostPlatform.system}.default
    inputs.piri.packages.${pkgs.stdenv.hostPlatform.system}.default
  ];
}
