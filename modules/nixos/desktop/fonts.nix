{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.custom.desktop.fonts;
in
{
  options.custom.desktop.fonts = {
    enable = lib.mkEnableOption "desktop fonts and fontconfig defaults";
  };

  config = lib.mkIf cfg.enable {
    fonts = {
      fontconfig = {
        enable = true;

        defaultFonts = {
          monospace = [
            "Maple Mono"
            "JetBrainsMono Nerd Font"
          ];
          sansSerif = [ "Public Sans" ];
          serif = [ "Noto Serif" ];
          emoji = [ "Noto Color Emoji" ];
        };
      };

      packages = with pkgs; [
        maple-mono-custom
        noto-fonts
        public-sans
        nerd-fonts.jetbrains-mono
        nerd-fonts.symbols-only
        noto-fonts-color-emoji
      ];
    };
  };
}
