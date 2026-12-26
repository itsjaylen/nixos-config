{ inputs, ... }:
{
  imports = [ inputs.luciole.homeModules.default ];

  programs.luciole = {
    enable = true;
    package = null; # Installed system-wide via the NixOS module (including XDG portal)
    settings = {
      schema_version = 1;
      browser = {
        color_scheme = "auto";
      };
    };
  };

  # Gruvbox Dark Hard + Green accent palette matching Colloid-Green-Dark-Gruvbox,
  # Papirus-Dark (green), Kitty, Rex Rune, and Yazi.
  xdg.configFile."luciole/colors.toml".text = ''
    # Automatic (Gruvbox Dark Hard + Green)
    [colors]
    primary = "#b8bb26"
    on_primary = "#1d2021"
    primary_container = "#3d4220"
    on_primary_container = "#ebdbb2"

    secondary = "#8ec07c"
    on_secondary = "#1d2021"
    secondary_container = "#32302f"
    on_secondary_container = "#d5c4a1"

    tertiary = "#fabd2f"
    on_tertiary = "#1d2021"
    tertiary_container = "#4a3b1c"
    on_tertiary_container = "#fbf1c7"

    error = "#fb4934"
    on_error = "#1d2021"
    error_container = "#4c1f1c"
    on_error_container = "#fbf1c7"

    surface = "#1d2021"
    surface_container_low = "#242424"
    surface_container = "#282828"
    surface_container_high = "#32302f"
    surface_container_highest = "#3c3836"
    on_surface = "#ebdbb2"
    on_surface_variant = "#a89984"

    outline_variant = "#504945"
    hover = "#3c3836"
    on_hover = "#fbf1c7"
    shadow = "#000000"
    scrim = "#000000"

    # Dark (Gruvbox Dark Hard + Green)
    [dark]
    primary = "#b8bb26"
    on_primary = "#1d2021"
    primary_container = "#3d4220"
    on_primary_container = "#ebdbb2"

    secondary = "#8ec07c"
    on_secondary = "#1d2021"
    secondary_container = "#32302f"
    on_secondary_container = "#d5c4a1"

    tertiary = "#fabd2f"
    on_tertiary = "#1d2021"
    tertiary_container = "#4a3b1c"
    on_tertiary_container = "#fbf1c7"

    error = "#fb4934"
    on_error = "#1d2021"
    error_container = "#4c1f1c"
    on_error_container = "#fbf1c7"

    surface = "#1d2021"
    surface_container_low = "#242424"
    surface_container = "#282828"
    surface_container_high = "#32302f"
    surface_container_highest = "#3c3836"
    on_surface = "#ebdbb2"
    on_surface_variant = "#a89984"

    outline_variant = "#504945"
    hover = "#3c3836"
    on_hover = "#fbf1c7"
    shadow = "#000000"
    scrim = "#000000"

    # Light (Gruvbox Light Hard + Green)
    [light]
    primary = "#79740e"
    on_primary = "#f9f5d7"
    primary_container = "#dfe0b5"
    on_primary_container = "#282828"

    secondary = "#427b58"
    on_secondary = "#f9f5d7"
    secondary_container = "#d8e2d3"
    on_secondary_container = "#282828"

    tertiary = "#b57614"
    on_tertiary = "#f9f5d7"
    tertiary_container = "#f0dfb6"
    on_tertiary_container = "#282828"

    error = "#9d0006"
    on_error = "#f9f5d7"
    error_container = "#f2c6c2"
    on_error_container = "#3c3836"

    surface = "#f9f5d7"
    surface_container_low = "#f2e5bc"
    surface_container = "#ebdbb2"
    surface_container_high = "#e2d1a7"
    surface_container_highest = "#d5c4a1"
    on_surface = "#282828"
    on_surface_variant = "#665c54"

    outline_variant = "#bdae93"
    hover = "#d5c4a1"
    on_hover = "#1d2021"
    shadow = "#000000"
    scrim = "#000000"
  '';
}
