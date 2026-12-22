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

    ssh = {
      wraps = "ssh";
      description = "Use kitten ssh for interactive Kitty sessions so F1 shares the connection";
      body = ''
        if test -n "$KITTY_WINDOW_ID"; and type -q kitten; and isatty stdin; and isatty stdout
            set -l use_kitten 1
            for arg in $argv
                if string match -qr '^-[A-Za-z]*[ONfGWVTs]' -- "$arg"
                    set use_kitten 0
                    break
                end
            end

            if test $use_kitten -eq 1
                kitten ssh $argv
                return $status
            end
        end

        command ssh $argv
      '';
    };

    sock = ''
      set -l target $argv[1]
      set -l host $argv[2]
      if test -z "$host"
          set host "jaylen@server.netbird.selfhosted"
      end

      set -l endpoint "ssh://$host/run/minecraft/rex.sock"
      set -l sessions_json (command rex -S "$endpoint" --autostart=false ls --json 2>/dev/null)
      if test $status -ne 0
          echo "Could not reach Minecraft Rex server at $endpoint"
          return 1
      end

      set -l session_id (printf '%s' "$sessions_json" | jq -r '.sessions[]? | select(.label == "minecraft") | .session_id' | head -n 1)
      if test -z "$session_id"
          echo "No active 'minecraft' session at $endpoint"
          return 1
      end

      set -l win_json (command rex -S "$endpoint" --autostart=false window ls -s "$session_id" --json 2>/dev/null)
      set -l tab_label ""
      if test -z "$target"
          set -l labels (printf '%s' "$win_json" | jq -r '.windows[]?.label')
          if test (count $labels) -eq 0
              echo "No active Minecraft console tabs at $endpoint"
              return 1
          else if test (count $labels) -eq 1
              set tab_label $labels[1]
          else if type -q fzf
              set tab_label (printf "%s\n" $labels | fzf --prompt="minecraft ($host)> " --height=40% --reverse)
              if test -z "$tab_label"
                  return 0
              end
          else
              echo "Multiple Minecraft consoles found at $endpoint:"
              printf "  %s\n" $labels
              echo "Usage: sock <server> [user@host]"
              return 1
          end
      else
          set tab_label $target
      end

      set -l window_id (printf '%s' "$win_json" | jq -r --arg label "$tab_label" '.windows[]? | select(.label == $label or .window_id == $label) | .window_id' | head -n 1)
      set -l block_id (printf '%s' "$win_json" | jq -r --arg label "$tab_label" '.windows[]? | select(.label == $label or .window_id == $label) | .focused_block_id // empty' | head -n 1)
      if test -z "$window_id"
          echo "Minecraft console tab '$tab_label' not found at $endpoint"
          return 1
      end

      if type -q rex-rune
          if test "$host" = "jaylen@server.netbird.selfhosted"
              set -l encoded_host (string replace -a '@' '%40' -- "$endpoint")
              command rex-rune "rex://session?host=$encoded_host&session=$session_id&tab=$window_id" >/dev/null 2>&1 &
              disown
          else
              command rex-rune --endpoint "$endpoint" --session "$session_id" --block "$block_id" >/dev/null 2>&1 &
              disown
          end
      else
          echo "Console: $tab_label ($window_id)"
          echo "Endpoint: $endpoint"
          command rex -S "$endpoint" --autostart=false capture -s "$session_id" -b "$block_id" --trim | tail -n 50
      end
    '';

    fwd = ''
      argparse 'h/host=' 'c/cancel' 'x/exit' 'o/open' -- $argv
      or return 1

      set -l host "jaylen@192.168.50.188"
      if set -q _flag_host
          set host $_flag_host
      end

      if set -q _flag_exit
          command ssh -O exit $host
          return $status
      end

      set -l spec $argv[1]
      set -l local_port ""
      set -l remote_port ""

      if test -z "$spec"
          if set -q _flag_cancel
              echo "Usage: fwd -c <port|local:remote> [-h host]"
              return 1
          end

          set -l lines (command ssh $host ss -tlnpH 2>/dev/null | awk '{ addr=$4; n=split(addr, a, ":"); port=a[n]; proc=""; if (match($6, /"[^"]+"/)) proc=substr($6, RSTART+1, RLENGTH-2); if (port ~ /^[0-9]+$/ && !seen[port]++) printf "%-6s %-24s %s\n", port, addr, proc }' | sort -n)
          if test (count $lines) -eq 0
              echo "No listening TCP ports found on $host"
              return 1
          end

          set -l pick (printf "%s\n" $lines | fzf --prompt="forward ($host)> " --height=45% --reverse --header="PORT   ADDRESS                  PROCESS")
          if test -z "$pick"
              return 0
          end
          set spec (string split -n ' ' -- $pick)[1]
      end

      if string match -q '*:*' -- "$spec"
          set -l parts (string split ':' -- "$spec")
          set local_port $parts[1]
          set remote_port $parts[2]
      else
          set local_port $spec
          set remote_port $spec
      end

      if set -q _flag_cancel
          command ssh -O cancel -L "127.0.0.1:$local_port:127.0.0.1:$remote_port" $host
          and echo "Closed forward 127.0.0.1:$local_port -> $host:$remote_port"
          return $status
      end

      if not command ssh -O check $host 2>/dev/null
          command ssh -fMN $host
          or return 1
      end

      command ssh -O forward -L "127.0.0.1:$local_port:127.0.0.1:$remote_port" $host
      or return 1

      echo "Forwarding http://127.0.0.1:$local_port -> $host:127.0.0.1:$remote_port"
      echo "Close with: fwd -c $local_port:$remote_port -h $host  (or fwd -x -h $host)"

      if set -q _flag_open; and type -q xdg-open
          xdg-open "http://127.0.0.1:$local_port" >/dev/null 2>&1 &
          disown
      end
    '';

    dep = {
      description = "Deploy NixOS server(s) with deploy-rs piped through nom";
      body = ''
        set -l flake_dir "$HOME/nixos-config"
        set -l target ""
        set -l deploy_args
        set -l nix_args
        set -l after_sep 0
        set -l expect_val 0

        for arg in $argv
            if test $after_sep -eq 1
                set -a nix_args $arg
            else if test $expect_val -eq 1
                set -a deploy_args $arg
                set expect_val 0
            else if test "$arg" = "--"
                set after_sep 1
            else if contains -- "$arg" -f --file -r --result-path --log-dir --ssh-user --profile-user --ssh-opts --groups --fast-connection --auto-rollback --hostname --magic-rollback --confirm-timeout --activation-timeout --temp-path --sudo --interactive-sudo --targets
                set -a deploy_args $arg
                set expect_val 1
            else if test -z "$target"; and not string match -q -- '-*' "$arg"
                set target $arg
            else
                set -a deploy_args $arg
            end
        end

        if test -z "$target"
            if type -q fzf; and isatty stdin
                set target (printf "%s\n" server compute k3s-agent all | fzf --prompt="deploy> " --height=25% --reverse)
                if test -z "$target"
                    return 0
                end
            else
                set target all
            end
        end

        set -l flake_target
        if test "$target" = "all"
            set flake_target "$flake_dir"
        else if string match -q '*#*' -- "$target"
            set flake_target "$target"
        else
            set flake_target "$flake_dir#$target"
        end

        if type -q nom
            command deploy --no-progress $deploy_args "$flake_target" -- --log-format internal-json -v $nix_args 2>&1 | nom --json
            return $pipestatus[1]
        else if test (count $nix_args) -gt 0
            command deploy $deploy_args "$flake_target" -- $nix_args
            return $status
        else
            command deploy $deploy_args "$flake_target"
            return $status
        end
      '';
    };
  };
}
