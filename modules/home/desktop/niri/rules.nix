''
  // WezTerm Initial Configure Workaround
  window-rule {
      match app-id=r"^org\.wezfurlong\.wezterm$"
      default-column-width {}
  }

  // Floating Firefox Picture-in-Picture
  window-rule {
      match app-id=r"firefox$" title="^Picture-in-Picture$"
      open-floating true
  }

  // Global Window Rules
  window-rule {
      opacity 0.9
      background-effect {
          blur true
          xray false
      }
  }

  // Translucent blurred Rex Rune window (matches Kitty's Gruvbox look)
  window-rule {
      match app-id=r"^(rex-rune|dev\.shuv\.rex-rune)$"
      opacity 0.72
      background-effect {
          blur true
          xray false
      }
  }

  window-rule {
        match app-id="scratchpad-term"
        open-floating true
        default-column-width { fixed 1200; }
        default-window-height { fixed 700; }
    }
''
