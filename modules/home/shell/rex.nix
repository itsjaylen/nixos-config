{
  host,
  inputs,
  lib,
  pkgs,
  username,
  ...
}:
let
  rexRunePkg = inputs.rex-rune.packages.${pkgs.stdenv.hostPlatform.system}.rex-rune;
  fontSize = if host == "laptop" then 15.0 else 16.0;
  panePadding = if host == "laptop" then 5.0 else 10.0;

  defaultHostsJson = builtins.toJSON [
    {
      collapsed = false;
      endpoint = "unix:///run/user/1000/rex/server.sock";
      label = host;
    }
    {
      collapsed = false;
      endpoint = "ssh://${username}@server.netbird.selfhosted";
      label = "Server";
    }
    {
      collapsed = false;
      endpoint = "ssh://${username}@server.netbird.selfhosted/run/minecraft/rex.sock";
      label = "Minecraft";
    }
    {
      collapsed = false;
      endpoint = "ssh://${username}@compute.netbird.selfhosted";
      label = "Compute";
    }
    {
      collapsed = false;
      endpoint = "ssh://${username}@k3s-agent.netbird.selfhosted";
      label = "K3s-Agent";
    }
  ];

  endpointMigrationsJson = builtins.toJSON {
    "ssh://${username}@192.168.50.188" = "ssh://${username}@server.netbird.selfhosted";
    "ssh://${username}@192.168.50.232" = "ssh://${username}@compute.netbird.selfhosted";
    "ssh://${username}@192.168.50.239" = "ssh://${username}@k3s-agent.netbird.selfhosted";
  };

  shortcutsJson = builtins.toJSON {
    shortcuts = [
      {
        keys = "f1";
        action = "pane.split";
        args.direction = "best_fit";
      }
      {
        keys = "f2";
        action = "pane.close";
      }
      {
        keys = "alt+1";
        action = "client.tab.goto";
        args.index = 1;
      }
      {
        keys = "alt+2";
        action = "client.tab.goto";
        args.index = 2;
      }
      {
        keys = "alt+3";
        action = "client.tab.goto";
        args.index = 3;
      }
      {
        keys = "alt+4";
        action = "client.tab.goto";
        args.index = 4;
      }
      {
        keys = "alt+5";
        action = "client.tab.goto";
        args.index = 5;
      }
      {
        keys = "alt+6";
        action = "client.tab.goto";
        args.index = 6;
      }
      {
        keys = "alt+7";
        action = "client.tab.goto";
        args.index = 7;
      }
      {
        keys = "alt+8";
        action = "client.tab.goto";
        args.index = 8;
      }
      {
        keys = "alt+9";
        action = "client.tab.goto";
        args.index = 9;
      }
      {
        keys = "ctrl+shift+q";
        action = "client.tab.close";
      }
      {
        keys = "ctrl+shift+left";
        action = "client.tab.previous";
      }
      {
        keys = "ctrl+shift+right";
        action = "client.tab.next";
      }
      {
        keys = "ctrl+shift+[";
        action = "pane.focus_previous";
      }
      {
        keys = "ctrl+shift+]";
        action = "pane.focus_next";
      }
      {
        keys = "super+c";
        action = "pane.copy";
      }
      {
        keys = "super+v";
        action = "pane.paste";
      }
      {
        keys = "ctrl+shift+backspace";
        action = "client.font.reset";
      }
    ];
  };
in
{
  home.packages = [ rexRunePkg ];

  # Gruvbox Dark Hard custom theme matching Kitty's themeFile & tab colors.
  xdg.configFile."rex-rune/themes/gruvbox-dark-hard.toml".text = ''
    name = "Gruvbox Dark Hard"
    appearance = "dark"
    ground = "#1d2021"
    ink = "#ebdbb2"
    accent = "#7c6f64"
    accent2 = "#d79921"
    card = "#1d2021"
    sidebar = "#1d2021"
    popover = "#282828"
    surface_raised = "#3c3836"
    border_subtle = "#3c3836"
    border_strong = "#7c6f64"
    muted = "#928374"
    live = "#b8bb26"
    warning = "#fabd2f"
    danger = "#fb4934"
    on_accent = "#fbf1c7"
    terminal_selection = "#504945"

    [terminal]
    background = "#1d2021"
    foreground = "#ebdbb2"
    cursor = "#ebdbb2"
    cursor_text = "#1d2021"
    selection_background = "#665c54"
    selection_foreground = "#fbf1c7"
    ansi = [
      "#1d2021",
      "#cc241d",
      "#98971a",
      "#d79921",
      "#458588",
      "#b16286",
      "#689d6a",
      "#a89984",
      "#928374",
      "#fb4934",
      "#b8bb26",
      "#fabd2f",
      "#83a598",
      "#d3869b",
      "#8ec07c",
      "#ebdbb2",
    ]
  '';

  # Kitty-style shortcuts (F1 split, F2 close, Alt+1..9 tabs, Super+c/v, etc.).
  xdg.configFile."rex-rune/shortcuts.json".text = shortcutsJson;

  # Merge Kitty-matching appearance settings & homelab hosts into workspace.json
  # while keeping the file writable so Rex Rune can persist active sessions & geometry.
  home.activation.rexRunePrefs = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    cfg_dir="''${XDG_CONFIG_HOME:-$HOME/.config}/rex-rune"
    cfg_file="$cfg_dir/workspace.json"
    mkdir -p "$cfg_dir"
    if [ ! -f "$cfg_file" ]; then
      printf '{}\n' > "$cfg_file"
    fi

    tmp_file="$(mktemp)"
    ${pkgs.jq}/bin/jq \
      --argjson default_hosts ${lib.escapeShellArg defaultHostsJson} \
      --argjson migrations ${lib.escapeShellArg endpointMigrationsJson} \
      --argjson font_size ${toString fontSize} \
      --argjson pane_padding ${toString panePadding} \
      '
      .chrome_theme = "custom:gruvbox-dark-hard"
      | .terminal_theme = "follow_chrome"
      | .terminal_theme_chosen = false
      | .terminal_theme_declared = true
      | .font_family = "Maple Mono"
      | .font_size = $font_size
      | .font_fallbacks = ["JetBrainsMono Nerd Font"]
      | .pane_density = "compact"
      | .pane_header = "on_hover"
      | .pane_padding = $pane_padding
      | .vertical_tabs = false
      | .sidebar_open = false
      | .interface = ((.interface // {}) + {
          tab_numbers: true,
          tab_icon_count: 0,
          close_confirm: "never",
          toolbar: "always"
        })
      | .hosts = (
          (.hosts // [])
          | map(.endpoint = ($migrations[.endpoint] // .endpoint))
          | reduce .[] as $h ([]; if any(.[]; .endpoint == $h.endpoint) then . else . + [$h] end)
          | . as $existing
          | $existing + ($default_hosts | map(select(.endpoint as $ep | ($existing | map(.endpoint) | index($ep)) == null)))
        )
      | if .sessions then
          .sessions = (
            .sessions
            | to_entries
            | reduce .[] as $e ({};
                if ($migrations | has($e.key)) then
                  .[$migrations[$e.key]] //= $e.value
                else
                  .[$e.key] = $e.value
                end
              )
          )
        else . end
      | if .last_host then .last_host = ($migrations[.last_host] // .last_host) else . end
      ' "$cfg_file" > "$tmp_file" && mv "$tmp_file" "$cfg_file"
  '';
}
