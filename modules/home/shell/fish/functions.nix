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

    rfwd = {
      description = "Easy port forwarding through Rex (local, reverse, fzf picker, list, stop)";
      body = ''
        argparse 'h/host=' 'r/reverse' 'b/bind=' 'o/open' 'f/foreground' 'l/list' 'c/close' 'x/all' 'help' -- $argv
        or return 1

        if set -q _flag_help
            echo "Usage:"
            echo "  rfwd [host] [port|local:remote]   Forward remote port -> localhost (default host: server)"
            echo "  rfwd [host]                       Pick a listening port interactively with fzf"
            echo "  rfwd -r [host] [port|rport:lport] Reverse-forward local port -> remote host"
            echo "  rfwd ls [host]                    List active forwards on host"
            echo "  rfwd stop [host] [id|all]         Close forward(s) (fzf picker if multiple)"
            echo ""
            echo "Flags:"
            echo "  -h, --host HOST     Target host (server, compute, k3s-agent, desktop, laptop, or ssh://...)"
            echo "  -r, --reverse       Reverse forward (remote listens -> local target)"
            echo "  -b, --bind ADDR     Bind address (default: 127.0.0.1; use '*' for all interfaces)"
            echo "  -o, --open          Open http://127.0.0.1:<port> in browser after starting"
            echo "  -f, --foreground    Run in foreground until Ctrl+C"
            echo "  -l, --list          List active forwards"
            echo "  -c, --close         Close forward(s)"
            echo "  -x, --all           Close all forwards on host"
            return 0
        end

        set -l action "forward"
        set -l args $argv

        if set -q _flag_list
            set action "list"
        else if set -q _flag_close; or set -q _flag_all
            set action "stop"
        else if test (count $args) -ge 1
            switch "$args[1]"
                case ls list
                    set action "list"
                    set args $args[2..]
                case stop close rm
                    set action "stop"
                    set args $args[2..]
            end
        end

        set -l host "server"
        set -l host_explicit 0
        if set -q _flag_host
            set host $_flag_host
            set host_explicit 1
        end

        if test "$action" = "list"
            if test $host_explicit -eq 0; and test (count $args) -ge 1
                set host $args[1]
                set args $args[2..]
            end
        else if test "$action" = "stop"
            if test (count $args) -ge 1; and test "$args[1]" = "all"
                set _flag_all 1
                set args $args[2..]
            end
            if test $host_explicit -eq 0; and test (count $args) -ge 1
                if contains -- "$args[1]" server compute k3s-agent desktop laptop minecraft
                    set host $args[1]
                    set host_explicit 1
                    set args $args[2..]
                end
            end
            if test (count $args) -ge 1; and test "$args[1]" = "all"
                set _flag_all 1
                set args $args[2..]
            end
        else
            # In forward mode, accept optional host name before port spec (e.g. `rfwd compute 8080`)
            if test $host_explicit -eq 0; and test (count $args) -ge 1
                if not string match -qr '^[0-9]+(:[^:]+){0,3}$' -- "$args[1]"; and not string match -q '*/*' -- "$args[1]"
                    set host $args[1]
                    set host_explicit 1
                    set args $args[2..]
                end
            end
        end

        set -l endpoint ""
        set -l ssh_host ""
        switch "$host"
            case server
                set endpoint "ssh://jaylen@server.netbird.selfhosted"
                set ssh_host "server"
            case compute
                set endpoint "ssh://jaylen@compute.netbird.selfhosted"
                set ssh_host "compute"
            case k3s-agent
                set endpoint "ssh://jaylen@k3s-agent.netbird.selfhosted"
                set ssh_host "k3s-agent"
            case desktop
                set endpoint "ssh://jaylen@desktop.netbird.selfhosted"
                set ssh_host "desktop"
            case laptop
                set endpoint "ssh://jaylen@laptop.netbird.selfhosted"
                set ssh_host "laptop"
            case minecraft
                set endpoint "ssh://jaylen@server.netbird.selfhosted/run/minecraft/rex.sock"
                set ssh_host "server"
            case '*://*'
                set endpoint "$host"
                set ssh_host (string replace -r '^ssh://([^/]+).*$' '$1' -- "$host")
            case '*@*'
                set endpoint "ssh://$host"
                set ssh_host "$host"
            case '*'
                set endpoint "$host"
                set ssh_host "$host"
        end

        if test "$action" = "list"
            command rex -S "$endpoint" --autostart=false forward ls -A
            return $status
        end

        if test "$action" = "stop"
            set -l fwds_json (command rex -S "$endpoint" --autostart=false forward ls -A --json 2>/dev/null)
            if test $status -ne 0
                echo "Could not reach Rex server on $host ($endpoint)" >&2
                return 1
            end

            set -l fwd_count (printf '%s' "$fwds_json" | jq '.forwards | length')
            if test "$fwd_count" -eq 0
                echo "No active forwards on $host."
                return 0
            end

            if set -q _flag_all
                set -l sessions (printf '%s' "$fwds_json" | jq -r '[.forwards[].session_id] | unique | .[]')
                for sid in $sessions
                    command rex -S "$endpoint" --autostart=false forward close -s "$sid" --all
                end
                echo "Closed all forwards on $host."
                return 0
            end

            if test (count $args) -ge 1
                for id in $args
                    set -l match (printf '%s' "$fwds_json" | jq -r --arg id "$id" '.forwards[] | select(.block_id == $id or (.block_id | endswith($id)) or (.listen | endswith(":" + $id))) | "\(.session_id)\t\(.block_id)\t\(.listen) -> \(.connect)"' | head -n 1)
                    if test -n "$match"
                        set -l parts (string split \t -- "$match")
                        command rex -S "$endpoint" --autostart=false forward close -s "$parts[1]" "$parts[2]"
                        and echo "Closed $parts[3] on $host"
                    else
                        command rex -S "$endpoint" --autostart=false forward close "$id"
                    end
                end
                return 0
            end

            if test "$fwd_count" -eq 1
                set -l row (printf '%s' "$fwds_json" | jq -r '.forwards[0] | "\(.session_id)\t\(.block_id)\t\(.listen) -> \(.connect)"')
                set -l parts (string split \t -- "$row")
                command rex -S "$endpoint" --autostart=false forward close -s "$parts[1]" "$parts[2]"
                and echo "Closed $parts[3] on $host"
                return $status
            end

            if type -q fzf
                set -l rows (printf '%s' "$fwds_json" | jq -r '.forwards[] | "\(.session_id)\t\(.block_id)\t\(.state)\t\(.direction)\t\(.listen) -> \(.connect)"')
                set -l picks (printf '%s\n' $rows | fzf --multi --with-nth=3,4,5 --delimiter='\t' --prompt="stop forward ($host)> " --height=40% --reverse)
                if test (count $picks) -eq 0
                    return 0
                end
                for pick in $picks
                    set -l parts (string split \t -- "$pick")
                    command rex -S "$endpoint" --autostart=false forward close -s "$parts[1]" "$parts[2]"
                    and echo "Closed $parts[5] on $host"
                end
                return 0
            end

            command rex -S "$endpoint" --autostart=false forward ls -A
            echo "Pass a forward ID/port or 'all' to close."
            return 1
        end

        # Forward mode
        set -l spec ""
        if test (count $args) -ge 1
            set spec $args[1]
        end

        if test -z "$spec"
            if not type -q fzf
                echo "Usage: rfwd [host] <port|local:remote>" >&2
                return 1
            end

            set -l lines
            set -l prompt_label
            if set -q _flag_reverse
                set lines (ss -tlnpH 2>/dev/null | awk '{ addr=$4; n=split(addr, a, ":"); port=a[n]; proc=""; if (match($6, /"[^"]+"/)) proc=substr($6, RSTART+1, RLENGTH-2); if (port ~ /^[0-9]+$/ && !seen[port]++) printf "%-6s %-24s %s\n", port, addr, proc }' | sort -n)
                set prompt_label "rex share (-> $host)> "
            else
                set lines (command ssh "$ssh_host" ss -tlnpH 2>/dev/null | awk '{ addr=$4; n=split(addr, a, ":"); port=a[n]; proc=""; if (match($6, /"[^"]+"/)) proc=substr($6, RSTART+1, RLENGTH-2); if (port ~ /^[0-9]+$/ && !seen[port]++) printf "%-6s %-24s %s\n", port, addr, proc }' | sort -n)
                set prompt_label "rex fwd ($host)> "
            end

            if test (count $lines) -eq 0
                echo "No listening TCP ports found." >&2
                return 1
            end

            set -l pick (printf "%s\n" $lines | fzf --prompt="$prompt_label" --height=45% --reverse --header="PORT   ADDRESS                  PROCESS")
            if test -z "$pick"
                return 0
            end
            set spec (string split -n ' ' -- $pick)[1]
        end

        set -l bind "127.0.0.1"
        if set -q _flag_bind
            set bind $_flag_bind
        end

        set -l dir_flag "-L"
        if set -q _flag_reverse
            set dir_flag "-R"
        end

        set -l rex_spec ""
        set -l listen_port ""
        set -l target_desc ""

        if string match -q '*/*' -- "$spec"
            set rex_spec "$spec"
            set target_desc "$spec"
        else
            set -l parts (string split ':' -- "$spec")
            switch (count $parts)
                case 1
                    set listen_port $parts[1]
                    set rex_spec "$bind:$parts[1]:127.0.0.1:$parts[1]"
                    set target_desc "127.0.0.1:$parts[1]"
                case 2
                    set listen_port $parts[1]
                    set rex_spec "$bind:$parts[1]:127.0.0.1:$parts[2]"
                    set target_desc "127.0.0.1:$parts[2]"
                case 3
                    set listen_port $parts[1]
                    set rex_spec "$bind:$parts[1]:$parts[2]:$parts[3]"
                    set target_desc "$parts[2]:$parts[3]"
                case 4
                    set bind $parts[1]
                    set listen_port $parts[2]
                    set rex_spec "$spec"
                    set target_desc "$parts[3]:$parts[4]"
                case '*'
                    echo "Invalid port spec: $spec" >&2
                    return 1
            end
        end

        if set -q _flag_foreground
            if set -q _flag_reverse
                echo "Sharing $host:$bind:$listen_port -> local:$target_desc (Ctrl+C to stop)"
            else
                echo "Forwarding http://$bind:$listen_port -> $host:$target_desc (Ctrl+C to stop)"
            end
            command rex -S "$endpoint" --autostart=false forward new $dir_flag "$rex_spec"
            return $status
        end

        set -l log_file (mktemp /tmp/rfwd.XXXXXX.log)
        command rex -S "$endpoint" --autostart=false forward new $dir_flag "$rex_spec" </dev/null >"$log_file" 2>&1 &
        set -l bg_pid $last_pid
        disown $bg_pid

        # Wait briefly so immediate failures (e.g. port in use, unreachable host) surface cleanly
        for _i in (seq 1 25)
            if not kill -0 $bg_pid 2>/dev/null
                echo "Rex forward failed:" >&2
                cat "$log_file" >&2
                rm -f "$log_file"
                return 1
            end
            if not set -q _flag_reverse; and test -n "$listen_port"; and test "$listen_port" != "0"
                if ss -tlnH "sport = :$listen_port" 2>/dev/null | grep -q .
                    break
                end
            end
            sleep 0.1
        end

        if not kill -0 $bg_pid 2>/dev/null
            echo "Rex forward failed:" >&2
            cat "$log_file" >&2
            rm -f "$log_file"
            return 1
        end

        rm -f "$log_file"

        if set -q _flag_reverse
            echo "Sharing $host:$bind:$listen_port -> local:$target_desc (via rex)"
            echo "Stop with: rfwd stop $host $listen_port  (or rfwd stop $host all)"
        else
            if test -n "$listen_port"
                echo "Forwarding http://$bind:$listen_port -> $host:$target_desc (via rex)"
                echo "Stop with: rfwd stop $host $listen_port  (or rfwd stop $host all)"
            else
                echo "Forwarding $rex_spec on $host (via rex)"
                echo "Stop with: rfwd stop $host"
            end

            if set -q _flag_open; and test -n "$listen_port"; and type -q xdg-open
                xdg-open "http://127.0.0.1:$listen_port" >/dev/null 2>&1 &
                disown
            end
        end
      '';
    };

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
