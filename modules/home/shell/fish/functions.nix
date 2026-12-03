_:

{
  programs.fish.functions = {
    set_kitty_colors = ''
      set color_file ~/.cache/ags/user/generated/kitty-colors.conf
      if test -f $color_file
          kitty @ set-colors --all --configured $color_file
      else
          echo "Color scheme file not found: $color_file"
      end
    '';

    y = ''
      set tmp (mktemp -t "yazi-cwd.XXXXXX")
      yazi $argv --cwd-file="$tmp"
      if read -z cwd < "$tmp"; and [ -n "$cwd" ]; and [ "$cwd" != "$PWD" ]
          builtin cd -- "$cwd"
      end
      rm -f -- "$tmp"
    '';

    sock = ''
      set -l target $argv[1]
      set -l host $argv[2]
      if test -z "$host"
          set host "jaylen@192.168.50.188"
      end

      if test -z "$target"
          set -l sockets (ssh $host 'find /run/minecraft -maxdepth 1 -type s -name "*.sock" 2>/dev/null | sort')
          if test (count $sockets) -eq 0
              echo "No active sockets found in /run/minecraft on $host"
              return 1
          else if test (count $sockets) -eq 1
              set target $sockets[1]
          else if type -q fzf
              set target (printf "%s\n" $sockets | fzf --prompt="tmux socket ($host)> " --height=40% --reverse)
              if test -z "$target"
                  return 0
              end
          else
              echo "Multiple sockets found on $host:"
              printf "  %s\n" $sockets
              echo "Usage: sock <name-or-path> [host]"
              return 1
          end
      else if not string match -q '/*' -- "$target"
          set target (string replace -r '\.sock$' "" -- "$target")
          set target "/run/minecraft/$target.sock"
      end

      echo "Attaching to $target on $host (Ctrl+b d to detach)..."
      if type -q kitten; and test -n "$KITTY_WINDOW_ID"
          kitten ssh -t $host tmux -S "$target" attach
      else
          ssh -t $host tmux -S "$target" attach
      end
    '';
  };
}
