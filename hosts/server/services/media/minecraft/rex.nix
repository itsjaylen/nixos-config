{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:

let
  mcCfg = config.services.minecraft-servers;
  enabledServers = lib.filterAttrs (_: s: s.enable) mcCfg.servers;

  rexPkg = inputs.rex.packages.${pkgs.stdenv.hostPlatform.system}.rex;
  rexBin = lib.getExe rexPkg;
  jqBin = lib.getExe pkgs.jq;
  flockBin = "${pkgs.util-linux}/bin/flock";
  rexSock = "/run/minecraft/rex.sock";
  sessionLabel = "minecraft";
  sessionLock = "/run/minecraft/rex-session.lock";
  terminfoDirs = "${rexPkg}/share/terminfo:";

  mkServerRexUnits =
    name: conf:
    let
      stateFile = "/run/minecraft/${name}.rex";
      workDir = "${mcCfg.dataDir}/${name}";

      envFlags =
        lib.concatMap (
          k:
          lib.optionals (conf.environment.${k} != null) [
            "--env"
            "${k}=${toString conf.environment.${k}}"
          ]
        ) (builtins.attrNames conf.environment)
        ++ lib.optionals (conf.path != [ ]) [
          "--env"
          "PATH"
        ];

      startScript = pkgs.writeShellScript "minecraft-server-${name}-rex-start" ''
        set -euo pipefail

        rex_cmd() {
          ${rexBin} -S ${lib.escapeShellArg rexSock} --autostart=false "$@"
        }

        # Serialize session/window creation so multiple Minecraft servers starting at
        # once share a single persistent "${sessionLabel}" session with one tab each.
        exec 9>${lib.escapeShellArg sessionLock}
        ${flockBin} 9

        session_id="$(rex_cmd ls --json 2>/dev/null | ${jqBin} -r --arg label ${lib.escapeShellArg sessionLabel} '.sessions[]? | select(.label == $label) | .session_id' | ${pkgs.coreutils}/bin/head -n1 || true)"

        if [ -z "$session_id" ]; then
          created="$(rex_cmd new ${lib.escapeShellArg sessionLabel} \
            -c ${lib.escapeShellArg workDir} \
            --window ${lib.escapeShellArg name} \
            --shell=none \
            ${lib.escapeShellArgs envFlags} \
            --json \
            -- ${lib.getExe conf.package} ${conf.jvmOpts})"

          session_id="$(printf '%s' "$created" | ${jqBin} -er '.session_id')"
          window_id="$(printf '%s' "$created" | ${jqBin} -er '.initial_windows[0].window_id')"
          block_id="$(printf '%s' "$created" | ${jqBin} -er '.initial_windows[0].block_ids[0]')"
        else
          # Close any stale tab with this server's label before creating a fresh one.
          stale_windows="$(rex_cmd window ls -s "$session_id" --json 2>/dev/null | ${jqBin} -r --arg name ${lib.escapeShellArg name} '.windows[]? | select(.label == $name) | .window_id' || true)"
          if [ -n "$stale_windows" ]; then
            for old_wid in $stale_windows; do
              rex_cmd window close "$old_wid" 2>/dev/null || true
            done
          fi

          created="$(rex_cmd window new ${lib.escapeShellArg name} \
            -s "$session_id" \
            -c ${lib.escapeShellArg workDir} \
            --shell=none \
            --focus=false \
            ${lib.escapeShellArgs envFlags} \
            --json \
            -- ${lib.getExe conf.package} ${conf.jvmOpts})"

          window_id="$(printf '%s' "$created" | ${jqBin} -er '.window_id')"
          block_id="$(printf '%s' "$created" | ${jqBin} -er '.block_ids[0]')"
        fi

        tmp_state="${stateFile}.tmp.$$"
        printf 'SESSION_ID=%q\nWINDOW_ID=%q\nBLOCK_ID=%q\n' "$session_id" "$window_id" "$block_id" > "$tmp_state"
        ${pkgs.coreutils}/bin/mv -f "$tmp_state" ${lib.escapeShellArg stateFile}

        ${flockBin} -u 9
        exec 9>&-

        rc=0
        rex_cmd wait "$block_id" >/dev/null || rc=$?

        rex_cmd window close "$window_id" 2>/dev/null || true
        ${pkgs.coreutils}/bin/rm -f ${lib.escapeShellArg stateFile}
        exit "$rc"
      '';

      startPostScript = pkgs.writeShellScript "minecraft-server-${name}-rex-start-post" ''
        set -euo pipefail
        ${conf.extraStartPost}
      '';

      stopScript = pkgs.writeShellScript "minecraft-server-${name}-rex-stop" ''
        set -euo pipefail

        main_pid="''${1:-}"

        # systemd has no ExecStopPre hook, so run extraStopPre here (matching nix-minecraft).
        ${conf.extraStopPre}

        rex_cmd() {
          ${rexBin} -S ${lib.escapeShellArg rexSock} --autostart=false "$@"
        }

        session_id=""
        window_id=""
        block_id=""
        if [ -r ${lib.escapeShellArg stateFile} ]; then
          # shellcheck disable=SC1090
          source ${lib.escapeShellArg stateFile} || true
          session_id="''${SESSION_ID:-}"
          window_id="''${WINDOW_ID:-}"
          block_id="''${BLOCK_ID:-}"
        fi

        if [ -z "$session_id" ]; then
          session_id="$(rex_cmd ls --json 2>/dev/null | ${jqBin} -r --arg label ${lib.escapeShellArg sessionLabel} '.sessions[]? | select(.label == $label) | .session_id' | ${pkgs.coreutils}/bin/head -n1 || true)"
        fi

        if [ -z "$session_id" ]; then
          exit 0
        fi

        if [ -z "$window_id" ] || [ -z "$block_id" ]; then
          win_json="$(rex_cmd window ls -s "$session_id" --json 2>/dev/null | ${jqBin} -c --arg name ${lib.escapeShellArg name} '.windows[]? | select(.label == $name)' | ${pkgs.coreutils}/bin/head -n1 || true)"
          if [ -n "$win_json" ]; then
            window_id="''${window_id:-$(printf '%s' "$win_json" | ${jqBin} -r '.window_id // empty')}"
            block_id="''${block_id:-$(printf '%s' "$win_json" | ${jqBin} -r '.focused_block_id // empty')}"
          fi
        fi

        if [ -z "$window_id" ] && [ -z "$block_id" ]; then
          exit 0
        fi

        ${
          if conf.stopCommand != null then
            ''
              if [ -n "$block_id" ]; then
                rex_cmd send-key -s "$session_id" -b "$block_id" ctrl+u 2>/dev/null || true
                rex_cmd send -s "$session_id" -b "$block_id" ${lib.escapeShellArg conf.stopCommand} 2>/dev/null || true
                rex_cmd send-key -s "$session_id" -b "$block_id" enter 2>/dev/null || true

                # Wait up to 65s (< TimeoutStopSec=75s) for graceful world save & exit.
                if ! rex_cmd wait "$block_id" --for 65s >/dev/null 2>&1; then
                  [ -n "$window_id" ] && rex_cmd window close "$window_id" 2>/dev/null || true
                fi
              elif [ -n "$window_id" ]; then
                rex_cmd window close "$window_id" 2>/dev/null || true
              fi
            ''
          else
            ''
              [ -n "$window_id" ] && rex_cmd window close "$window_id" 2>/dev/null || true
            ''
        }

        # Let ExecStart finish closing the tab and removing stateFile cleanly.
        if [ -n "$main_pid" ]; then
          for _ in $(${pkgs.coreutils}/bin/seq 1 25); do
            kill -0 "$main_pid" 2>/dev/null || break
            ${pkgs.coreutils}/bin/sleep 0.2
          done
        fi
      '';
    in
    {
      name = "minecraft-server-${name}";
      value = {
        after = [ "minecraft-rex.service" ];
        requires = [ "minecraft-rex.service" ];

        # Replace nix-minecraft's tmux hooks with Rex so tmux is never referenced or invoked.
        serviceConfig = {
          Type = lib.mkForce "simple";
          GuessMainPID = lib.mkForce false;
          ExecStart = lib.mkForce "${startScript}";
          ExecStartPost = lib.mkForce (if conf.extraStartPost == "" then null else "${startPostScript}");
          ExecStop = lib.mkForce "${stopScript} $MAINPID";
        };
      };
    };

  sockScript = pkgs.writeShellScriptBin "sock" ''
    set -euo pipefail

    rex_cmd() {
      ${rexBin} -S ${lib.escapeShellArg rexSock} --autostart=false "$@"
    }

    get_session_id() {
      local sid
      sid="$(rex_cmd ls --json 2>/dev/null | ${jqBin} -r --arg label ${lib.escapeShellArg sessionLabel} '.sessions[]? | select(.label == $label) | .session_id' | ${pkgs.coreutils}/bin/head -n1 || true)"
      if [ -z "$sid" ]; then
        echo "No active '${sessionLabel}' Rex session on ${rexSock}" >&2
        exit 1
      fi
      printf '%s\n' "$sid"
    }

    pick_target() {
      local sid="$1"
      local requested="''${2:-}"
      local win_json
      win_json="$(rex_cmd window ls -s "$sid" --json 2>/dev/null)"

      if [ -n "$requested" ]; then
        local bid
        bid="$(printf '%s' "$win_json" | ${jqBin} -r --arg q "$requested" '.windows[]? | select(.label == $q or .window_id == $q) | .focused_block_id // empty' | ${pkgs.coreutils}/bin/head -n1)"
        if [ -z "$bid" ]; then
          echo "Minecraft console tab '$requested' not found in session '${sessionLabel}'" >&2
          exit 1
        fi
        printf '%s\n' "$bid"
        return 0
      fi

      mapfile -t labels < <(printf '%s' "$win_json" | ${jqBin} -r '.windows[]?.label')
      if [ "''${#labels[@]}" -eq 0 ]; then
        echo "No active Minecraft console tabs in session '${sessionLabel}'" >&2
        exit 1
      elif [ "''${#labels[@]}" -eq 1 ]; then
        printf '%s' "$win_json" | ${jqBin} -r '.windows[0].focused_block_id'
        return 0
      else
        echo "Multiple Minecraft consoles active:" >&2
        printf '  %s\n' "''${labels[@]}" >&2
        echo "Specify a server name, e.g.: sock logs ''${labels[0]}" >&2
        exit 1
      fi
    }

    cmd="''${1:-ls}"
    case "$cmd" in
      ls|list)
        if sid="$(get_session_id 2>/dev/null)"; then
          echo "Active Minecraft consoles (session: ${sessionLabel}):"
          rex_cmd window ls -s "$sid" --json 2>/dev/null | ${jqBin} -r '.windows[]? | "  \(.label)\t\(.window_id)"'
        else
          echo "No active Minecraft consoles on ${rexSock}"
        fi
        echo ""
        echo "Rex socket: ${rexSock}"
        echo "Remote endpoint: ssh://jaylen@server.netbird.selfhosted${rexSock}"
        ;;
      logs|capture)
        sid="$(get_session_id)"
        bid="$(pick_target "$sid" "''${2:-}")"
        rex_cmd capture -s "$sid" -b "$bid" --trim
        ;;
      send)
        shift
        if [ "$#" -eq 0 ]; then
          echo "Usage: sock send [server] -- <command...>" >&2
          echo "   or: sock send <command...>" >&2
          exit 1
        fi
        target=""
        if [ "$#" -ge 2 ] && [ "$2" = "--" ]; then
          target="$1"
          shift 2
        elif [ "$1" = "--" ]; then
          shift
        fi
        sid="$(get_session_id)"
        bid="$(pick_target "$sid" "$target")"
        text="$*"
        rex_cmd send -s "$sid" -b "$bid" "$text"
        rex_cmd send-key -s "$sid" -b "$bid" enter
        ;;
      -h|--help|help)
        cat <<'EOF'
    Usage:
      sock [ls]                         List active Minecraft console tabs
      sock logs [server]                Print console scrollback for a server
      sock send [server] -- <cmd...>    Send a command to a Minecraft console
      sock <server>                     Print recent console lines for a server

    Interactive console: connect with rex-rune to the "Minecraft" host
      (ssh://jaylen@server.netbird.selfhosted${rexSock})
    EOF
        ;;
      *)
        sid="$(get_session_id)"
        bid="$(pick_target "$sid" "$cmd")"
        rex_cmd capture -s "$sid" -b "$bid" --trim | ${pkgs.coreutils}/bin/tail -n 50
        ;;
    esac
  '';
in
{
  config = lib.mkIf mcCfg.enable {
    environment.systemPackages = [ sockScript ];

    # Give the locked `minecraft` service user a real shell so opening a new tab or
    # split on the Minecraft Rex host gives a shell in /srv/minecraft instead of
    # exiting with "This account is currently not available." (per Rex's shared
    # server docs; the account stays password-locked with no SSH access).
    users.users.${mcCfg.user}.shell = pkgs.bashInteractive;

    # Shared persistent Rex server dedicated to Minecraft server consoles.
    # All enabled Minecraft servers appear as tabs inside the single "minecraft"
    # session. Members of the `minecraft` group (including `jaylen`) can attach over
    # `ssh://jaylen@server.netbird.selfhosted/run/minecraft/rex.sock` in rex-rune
    # or with `rex -S /run/minecraft/rex.sock`.
    systemd.services = {
      minecraft-rex = {
        description = "Rex Server for Minecraft Consoles";
        documentation = [ "https://superlogical.com" ];
        wants = [ "network-online.target" ];
        after = [ "network-online.target" ];
        wantedBy = [ "multi-user.target" ];

        # Never kill running Minecraft consoles during nixos-rebuild / deploy-rs switches.
        restartIfChanged = false;

        environment = {
          XDG_RUNTIME_DIR = "/run/minecraft";
          REX_RUNTIME_DIR = "/run/minecraft";
          TERMINFO_DIRS = terminfoDirs;
          GODEBUG = "";
          REX_CGROUP_DELEGATED = "1";
        };

        serviceConfig = {
          Type = "notify";
          NotifyAccess = "main";
          User = mcCfg.user;
          Group = mcCfg.group;
          ExecStart = lib.escapeShellArgs [
            rexBin
            "server"
            "run"
            "--listen"
            rexSock
            "--state-dir"
            "/var/lib/minecraft-rex"
            "--socket-mode"
            "0660"
            "--restore=false"
            "--no-fs"
            "--log-format"
            "text"
          ];
          StandardOutput = "journal";
          StandardError = "journal";
          Restart = "on-failure";
          RestartSec = "5s";
          KillMode = "mixed";
          OOMPolicy = "continue";
          Delegate = true;
          DelegateSubgroup = "server";
          StateDirectory = "minecraft-rex";
          StateDirectoryMode = "0700";
          RuntimeDirectory = "minecraft";
          RuntimeDirectoryMode = "0755";
          RuntimeDirectoryPreserve = "yes";
          UMask = "0007";
        };
      };
    }
    // lib.mapAttrs' mkServerRexUnits enabledServers;
  };
}
