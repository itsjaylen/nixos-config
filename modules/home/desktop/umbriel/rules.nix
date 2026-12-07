{
  scratchpad = [
    # Dedicated quick drop-down terminal (Mod+Grave)
    {
      name = "term";
      spawn_when_empty = "kitty --class float.dropterm";
      hide_when_empty = true;
      proportional_size = true;
    }

    # Multi-window rotating scratch workspace (Mod+S / Mod+Shift+S / Mod+Tab)
    {
      name = "scratch";
      proportional_size = true;
      layout = {
        mode = "dwindle";
        struts = {
          left = 120;
          right = 120;
          top = 80;
          bottom = 80;
        };
      };
    }
  ];

  window_rule = [
    # Global window opacity & blur
    {
      opacity = 0.9;
      blur = true;
    }

    # Translucent blurred Rex Rune window (matches Kitty's blurred look as closely as possible;
    # Rex Rune renders an opaque surface so compositor opacity drives the backdrop blur).
    {
      match.app_id = "^(rex-rune|dev\\.shuv\\.rex-rune)$";
      opacity = 0.72;
      blur = true;
    }

    # Live blur behind floating and scratchpad windows
    {
      match.is_floating = true;
      blur_optimized = false;
    }
    {
      match.is_scratchpad = true;
      blur_optimized = false;
    }

    # Show title bars only in stacking layout
    {
      match.layout = "stacking";
      title_bar = "on";
    }

    # Floating Firefox Picture-in-Picture
    {
      match = {
        app_id = "firefox$";
        title = "^Picture-in-Picture$";
      };
      default_floating = true;
    }

    # Drop-down terminal scratchpad
    {
      match.app_id = "^float\\.dropterm$";
      default_scratchpad = "term";
      default_floating = true;
      default_floating_size = {
        width = 0.4;
        height = 0.6;
      };
      default_position = {
        x = 50;
        y = 0;
        anchor = "right";
      };
    }

    # Noctalia & Umbriel portal dialogs
    {
      match.app_id = "^dev\\.noctalia\\.Noctalia$";
      default_floating = true;
      default_floating_size_px = {
        width = 1020;
        height = 900;
      };
    }
    {
      match.app_id = "^dev\\.noctalia\\.UmbrielSharePicker$";
      default_floating = true;
      default_floating_size_px = {
        width = 800;
        height = 600;
      };
    }
  ];

  layer_rule = [
    {
      match.namespace = ''^noctalia-(bar-[^"]+|notification|dock|panel|attached-panel|osd|desktop-widget-[^"]*)$'';
      blur = true;
      blur_ignore_alpha = 0.5;
      blur_popups = true;
    }
    {
      match.namespace = "^noctalia-(notification|dock|panel|attached-panel|osd)$";
      blur_optimized = false;
    }
  ];
}
