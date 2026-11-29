{ cycleLayout }:
{
  # System & Launcher
  "Mod+Shift+Slash" = {
    action = "cheatsheet-toggle";
    repeat = false;
  };
  "Mod+Return" = {
    action = "spawn kitty";
    repeat = false;
  };
  "Mod" = "spawn noctalia msg panel-toggle launcher";
  "Mod+D" = {
    action = "spawn noctalia msg panel-toggle launcher";
    repeat = false;
  };
  "Mod+E" = {
    action = "spawn dolphin";
    repeat = false;
  };
  "Mod+Ctrl+V" = {
    action = "spawn noctalia msg panel-toggle clipboard";
    repeat = false;
  };
  "Super+Alt+L" = {
    action = "spawn swaylock";
    repeat = false;
  };
  "Mod+Shift+E" = {
    action = "session-quit";
    repeat = false;
  };
  "Mod+Shift+P" = {
    action = "dpms-off";
    repeat = false;
  };
  "Mod+Escape" = {
    action = "shortcuts-inhibit-toggle";
    allow_when_inhibited = true;
    repeat = false;
  };

  # Audio, Media & Brightness
  "XF86AudioRaiseVolume" = {
    action = "spawn wpctl set-volume @DEFAULT_AUDIO_SINK@ 0.1+ -l 1.0";
    allow_when_locked = true;
  };
  "XF86AudioLowerVolume" = {
    action = "spawn wpctl set-volume @DEFAULT_AUDIO_SINK@ 0.1-";
    allow_when_locked = true;
  };
  "XF86AudioMute" = {
    action = "spawn wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle";
    allow_when_locked = true;
    repeat = false;
  };
  "XF86AudioMicMute" = {
    action = "spawn wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle";
    allow_when_locked = true;
    repeat = false;
  };
  "XF86AudioPlay" = {
    action = "spawn playerctl play-pause";
    allow_when_locked = true;
    repeat = false;
  };
  "XF86AudioStop" = {
    action = "spawn playerctl stop";
    allow_when_locked = true;
    repeat = false;
  };
  "XF86AudioPrev" = {
    action = "spawn playerctl previous";
    allow_when_locked = true;
  };
  "XF86AudioNext" = {
    action = "spawn playerctl next";
    allow_when_locked = true;
  };
  "XF86MonBrightnessUp" = {
    action = "spawn brightnessctl --class=backlight set +10%";
    allow_when_locked = true;
  };
  "XF86MonBrightnessDown" = {
    action = "spawn brightnessctl --class=backlight set 10%-";
    allow_when_locked = true;
  };

  # Overview, Scratchpads & Window Actions
  "Mod+O" = {
    action = "overview-toggle";
    repeat = false;
  };
  "Mod+Q" = {
    action = "window-close";
    repeat = false;
  };
  "Mod+Grave" = "scratchpad-toggle term";
  "Mod+S" = "scratchpad-toggle scratch";
  "Mod+Shift+S" = {
    action = "window-toggle-scratchpad scratch";
    repeat = false;
  };
  "Mod+Tab" = "scratchpad-window-show-next scratch";
  "Mod+Shift+Tab" = "scratchpad-window-show-previous scratch";

  # Focus Navigation
  "Mod+Left" = "window-focus-left";
  "Mod+Down" = "window-focus-down";
  "Mod+Up" = "window-focus-up";
  "Mod+Right" = "window-focus-right";
  "Mod+H" = "window-focus-left";
  "Mod+J" = "window-focus-down";
  "Mod+K" = "window-focus-up";
  "Mod+L" = "window-focus-right";
  "Mod+Home" = "column-focus-first";
  "Mod+End" = "column-focus-last";

  # Window & Column Movement
  "Mod+Ctrl+Left" = "column-move-left";
  "Mod+Ctrl+Down" = "window-move-down";
  "Mod+Ctrl+Up" = "window-move-up";
  "Mod+Ctrl+Right" = "column-move-right";
  "Mod+Ctrl+H" = "column-move-left";
  "Mod+Ctrl+J" = "window-move-down";
  "Mod+Ctrl+K" = "window-move-up";
  "Mod+Ctrl+L" = "column-move-right";
  "Mod+Ctrl+Home" = "column-move-to-first";
  "Mod+Ctrl+End" = "column-move-to-last";

  # Monitor Navigation
  "Mod+Shift+Left" = "output-focus-left";
  "Mod+Shift+Down" = "output-focus-down";
  "Mod+Shift+Up" = "output-focus-up";
  "Mod+Shift+Right" = "output-focus-right";
  "Mod+Shift+H" = "output-focus-left";
  "Mod+Shift+J" = "output-focus-down";
  "Mod+Shift+K" = "output-focus-up";
  "Mod+Shift+L" = "output-focus-right";

  "Mod+Shift+Ctrl+Left" = "column-move-to-output-left";
  "Mod+Shift+Ctrl+Down" = "column-move-to-output-down";
  "Mod+Shift+Ctrl+Up" = "column-move-to-output-up";
  "Mod+Shift+Ctrl+Right" = "column-move-to-output-right";
  "Mod+Shift+Ctrl+H" = "column-move-to-output-left";
  "Mod+Shift+Ctrl+J" = "column-move-to-output-down";
  "Mod+Shift+Ctrl+K" = "column-move-to-output-up";
  "Mod+Shift+Ctrl+L" = "column-move-to-output-right";

  # Workspaces
  "Mod+Page_Down" = "workspace-next";
  "Mod+Page_Up" = "workspace-previous";
  "Mod+U" = "workspace-next";
  "Mod+I" = "workspace-previous";
  "Mod+Ctrl+Page_Down" = "column-move-to-workspace-next";
  "Mod+Ctrl+Page_Up" = "column-move-to-workspace-previous";
  "Mod+Ctrl+U" = "column-move-to-workspace-next";
  "Mod+Ctrl+I" = "column-move-to-workspace-previous";
  "Mod+Shift+Page_Down" = "workspace-move-down";
  "Mod+Shift+Page_Up" = "workspace-move-up";
  "Mod+Shift+U" = "workspace-move-down";
  "Mod+Shift+I" = "workspace-move-up";

  "Mod+1" = "workspace-switch 1";
  "Mod+2" = "workspace-switch 2";
  "Mod+3" = "workspace-switch 3";
  "Mod+4" = "workspace-switch 4";
  "Mod+5" = "workspace-switch 5";
  "Mod+6" = "workspace-switch 6";
  "Mod+7" = "workspace-switch 7";
  "Mod+8" = "workspace-switch 8";
  "Mod+9" = "workspace-switch 9";
  "Mod+Ctrl+1" = "column-move-to-workspace 1";
  "Mod+Ctrl+2" = "column-move-to-workspace 2";
  "Mod+Ctrl+3" = "column-move-to-workspace 3";
  "Mod+Ctrl+4" = "column-move-to-workspace 4";
  "Mod+Ctrl+5" = "column-move-to-workspace 5";
  "Mod+Ctrl+6" = "column-move-to-workspace 6";
  "Mod+Ctrl+7" = "column-move-to-workspace 7";
  "Mod+Ctrl+8" = "column-move-to-workspace 8";
  "Mod+Ctrl+9" = "column-move-to-workspace 9";

  # Mouse Wheel Navigation
  "Mod+WheelDown" = {
    action = "workspace-next";
    cooldown_ms = 150;
  };
  "Mod+WheelUp" = {
    action = "workspace-previous";
    cooldown_ms = 150;
  };
  "Mod+Ctrl+WheelDown" = {
    action = "column-move-to-workspace-next";
    cooldown_ms = 150;
  };
  "Mod+Ctrl+WheelUp" = {
    action = "column-move-to-workspace-previous";
    cooldown_ms = 150;
  };
  "Mod+WheelRight" = "window-focus-right";
  "Mod+WheelLeft" = "window-focus-left";
  "Mod+Ctrl+WheelRight" = "column-move-right";
  "Mod+Ctrl+WheelLeft" = "column-move-left";
  "Mod+Shift+WheelDown" = "window-focus-right";
  "Mod+Shift+WheelUp" = "window-focus-left";
  "Mod+Ctrl+Shift+WheelDown" = "column-move-right";
  "Mod+Ctrl+Shift+WheelUp" = "column-move-left";

  # Tab Groups
  "Mod+G" = {
    action = "column-toggle-tabbed";
    repeat = false;
  };
  "Mod+Shift+G" = {
    action = "column-toggle-tab-bar";
    repeat = false;
  };
  "Mod+Alt+Right" = "column-focus-tab-next";
  "Mod+Alt+Left" = "column-focus-tab-previous";
  "Mod+Alt+L" = "column-focus-tab-next";
  "Mod+Alt+H" = "column-focus-tab-previous";
  "Mod+Alt+Shift+Right" = "column-move-tab-next";
  "Mod+Alt+Shift+Left" = "column-move-tab-previous";
  "Mod+Alt+Shift+L" = "column-move-tab-next";
  "Mod+Alt+Shift+H" = "column-move-tab-previous";

  # Layout, Sizing & Window States
  "Mod+Space" = {
    action = "spawn ${cycleLayout}";
    repeat = false;
  };
  "Mod+Alt+T" = {
    action = "layout-toggle-split";
    repeat = false;
  };
  "Mod+BracketLeft" = "window-consume-or-expel-left";
  "Mod+BracketRight" = "window-consume-or-expel-right";
  "Mod+Comma" = "window-consume-from-left";
  "Mod+Period" = "window-consume-from-right";

  "Mod+R" = "window-cycle-primary-extent";
  "Mod+Shift+R" = "window-cycle-primary-extent-back";
  "Mod+Ctrl+Shift+R" = "window-cycle-secondary-extent";
  "Mod+Ctrl+R" = "window-set-secondary-extent 0.5";

  "Mod+F" = {
    action = "window-toggle-maximize";
    repeat = false;
  };
  "Mod+Shift+F" = {
    action = "window-toggle-fullscreen";
    repeat = false;
  };
  "Mod+M" = {
    action = "window-toggle-maximize-to-edges";
    repeat = false;
  };
  "Mod+Ctrl+F" = "window-set-primary-extent 1.0";

  "Mod+C" = "column-center";
  "Mod+Ctrl+C" = "window-center";

  "Mod+Minus" = "window-modify-primary-extent -0.1";
  "Mod+Equal" = "window-modify-primary-extent +0.1";
  "Mod+Shift+Minus" = "window-modify-secondary-extent -0.1";
  "Mod+Shift+Equal" = "window-modify-secondary-extent +0.1";

  "Mod+V" = {
    action = "window-toggle-floating";
    repeat = false;
  };
  "Mod+Shift+V" = {
    action = "window-focus-switch-floating";
    repeat = false;
  };

  # Screenshots & GPU Screen Recorder
  "Print" = {
    action = "spawn $HOME/.config/niri/scripts/uploader.sh --fast";
    repeat = false;
  };
  "Mod+Print" = {
    action = "spawn noctalia msg screenshot-region";
    repeat = false;
  };
  "Ctrl+Print" = {
    action = "spawn noctalia msg screenshot-fullscreen";
    repeat = false;
  };
  "Alt+Print" = {
    action = "spawn noctalia msg screenshot-window";
    repeat = false;
  };
  "Alt+F10" = {
    action = "spawn killall -SIGUSR1 gpu-screen-recorder && notify-send 'GPU Screen Recorder' 'Replay clip saved!' -i video-x-generic";
    repeat = false;
  };
  "Alt+Z" = {
    action = "spawn pkill gpu-screen-rec || gpu-screen-recorder-gtk";
    repeat = false;
  };
  "Alt+F9" = {
    action = "spawn killall -SIGINT gpu-screen-recorder || gpu-screen-recorder -w DP-2 -f 60 -c mp4 -a default_output -o ~/Videos/Replays";
    repeat = false;
  };
}
