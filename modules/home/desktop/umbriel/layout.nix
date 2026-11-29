{
  layout = {
    # Options: "scrolling", "dwindle", "master", "stacking"
    # Cycle on the fly per workspace with Mod+Space
    mode = "scrolling";
    gap = 16;
    extent_presets = [
      0.33333
      0.5
      0.66667
    ];

    scrolling = {
      default_extent_fraction = 0.5;
      center_focused = "never";
      center_underfull_strip = false;
    };

    tabs = {
      default_display = "normal";
      new_tab_position = "after_active";
      wrap_focus = true;
      scroll_switches_tabs = true;
      middle_click_closes = true;
    };
  };

  appearance = {
    prefer_no_csd = true;
    border_width = 4;
    corner_radius = 0;
    shadow.enabled = false;

    blur = {
      enabled = true;
      optimized = true;
      passes = 4;
      radius = 6;
      noise = 0.02;
      brightness = 0.9;
      contrast = 0.95;
      saturation = 1.15;
    };

    tab_bar = {
      style = "titles";
      position = "top";
      height = 24;
      visible = true;
      hide_when_single = false;
    };
  };

  animation = {
    enabled = true;

    windows_in = {
      enabled = true;
      effect = "shattered-glass";
      duration_ms = 900;
      curve = "linear";
    };

    windows_out = {
      enabled = true;
      effect = "shattered-glass";
      duration_ms = 800;
      curve = "linear";
    };
  };
}
