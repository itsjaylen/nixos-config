{
  config,
  lib,
  pkgs,
  username,
  ...
}:
let
  cfg = config.custom.desktop.displayManager;
in
{
  options.custom.desktop.displayManager = {
    enable = lib.mkEnableOption "Noctalia Greeter (greetd) display manager and input configuration";
  };

  config = lib.mkIf cfg.enable {
    services.displayManager.noctalia-greeter = {
      enable = true;
      passwordlessSyncUsers = [ username ];

      cursorTheme = {
        package = pkgs.bibata-cursors;
        name = "Bibata-Modern-Ice";
      };

      # Wallpaper path, palette, and monitor layout are intentionally left unset
      # here so `noctalia msg greeter-sync` (and Noctalia auto-sync) can push
      # them dynamically to /var/lib/noctalia-greeter/sync.toml.
      settings = {
        cursor.size = 24;
        keyboard.layout = "us";

        appearance = {
          theme_mode = "dark";
          font_family = "Public Sans";
          corner_radius_scale = 1.2;
          password_style = "random"; # "default" or "random"
          hide_logo = true;
          power_buttons_position = "bottom-right"; # "bottom-right", "bottom-left", "top-left", "top-right", "hidden"
          scheme_selector_position = "top-right";

          wallpaper = {
            fill_mode = "crop";
            blur = 0.65;
            tint = 0.35;
          };
        };

        clock = {
          enabled = true;
          position = "above-panel"; # "above-panel", "top-left", "top-center", "top-right", "bottom-*"
          time_format = "{:%-I:%M %p}";
          date_format = "%A, %B %-d";
          time_font_size = 64;
          date_font_size = 16;
        };
      };
    };

    services.libinput.enable = true;
    systemd.settings.Manager.DefaultTimeoutStopSec = "10s";
  };
}
