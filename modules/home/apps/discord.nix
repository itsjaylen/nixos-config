{ pkgs, ... }:

{
  home.packages = with pkgs; [
    legcord
    discord-phoenix
    vesktop
  ];
}
