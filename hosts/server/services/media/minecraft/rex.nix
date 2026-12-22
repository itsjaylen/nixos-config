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
  rexSock = "/run/minecraft/rex.sock";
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

        # Clean up any leftover session with this server's label from an unclean shutdown.
        existing_sessions="$(rex_cmd ls --json 2>/dev/null | ${jqBin} -r --arg name ${lib.escapeShellArg name} '.sessions[]? | select(.label == $name) | .session_id' || true)"
        if [ -n "$existing_sessions" ]; then
          # shellcheck disable=SC2086
          rex_cmd kill $existing_sessions 2>/dev/null || true
        fi

        created="$(rex_cmd new ${lib.escapeShellArg name} \
          -c ${lib.escapeShellArg workDir} \
          --window console \
          --shell=none \
          ${lib.escapeShellArgs envFlags} \
          --json \
          -- ${lib.getExe conf.package} ${conf.jvmOpts})"

        session_id="$(printf '%s' "$created" | ${jqBin} -er '.session_id')"
        block_id="$(printf '%s' "$created" | ${jqBin} -er '.initial_windows[0].block_ids[0]')"

        tmp_state="${stateFile}.tmp.$$"
        printf 'SESSION_ID=%q\nBLOCK_ID=%q\n' "$session_id" "$block_id" > "$tmp_state"
        ${pkgs.coreutils}/bin/mv -f "$tmp_state" ${lib.escapeShellArg stateFile}

        rc=0
        rex_cmd wait "$block_id" >/dev/null || rc=$?

        rex_cmd kill "$session_id" 2>/dev/null || true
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
        block_id=""
        if [ -r ${lib.escapeShellArg stateFile} ]; then
          # shellcheck disable=SC1090
          source ${lib.escapeShellArg stateFile} || true
          session_id="''${SESSION_ID:-}"
          block_id="''${BLOCK_ID:-}"
        fi

        if [ -z "$session_id" ]; then
          session_id="$(rex_cmd ls --json 2>/dev/null | ${jqBin} -r --arg name ${lib.escapeShellArg name} '.sessions[]? | select(.label == $name) | .session_id' | ${pkgs.coreutils}/bin/head -n1 || true)"
        fi

        if [ -z "$session_id" ]; then
          exit 0
        fi

        if [ -z "$block_id" ]; then
          block_id="$(rex_cmd session inspect "$session_id" --json 2>/dev/null | ${jqBin} -r '.windows[0]?.focused_block_id // empty' || true)"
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
                  rex_cmd kill "$session_id" 2>/dev/null || true
                fi
              else
                rex_cmd kill "$session_id" 2>/dev/null || true
              fi
            ''
          else
            ''
              rex_cmd kill "$session_id" 2>/dev/null || true
            ''
        }

        # Let ExecStart finish removing the empty session and state file cleanly.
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

    pick_session() {
      local requested="''${1:-}"
      local sessions_json
      sessions_json="$(rex_cmd ls --json 2>/dev/null)"

      if [ -n "$requested" ]; then
        local sid
        sid="$(printf '%s' "$sessions_json" | ${jqBin} -r --arg q "$requested" '.sessions[]? | select(.label == $q or .session_id == $q) | .session_id' | ${pkgs.coreutils}/bin/head -n1)"
        if [ -z "$sid" ]; then
          echo "Minecraft Rex session '$requested' not found on ${rexSock}" >&2
          exit 1
        fi
        printf '%s\n' "$sid"
        return 0
      fi

      mapfile -t labels < <(printf '%s' "$sessions_json" | ${jqBin} -r '.sessions[]?.label')
      if [ "''${#labels[@]}" -eq 0 ]; then
        echo "No active Minecraft Rex sessions on ${rexSock}" >&2
        exit 1
      elif [ "''${#labels[@]}" -eq 1 ]; then
        printf '%s' "$sessions_json" | ${jqBin} -r '.sessions[0].session_id'
        return 0
      else
        echo "Multiple Minecraft Rex sessions active:" >&2
        printf '  %s\n' "''${labels[@]}" >&2
        echo "Specify a session name, e.g.: sock logs ''${labels[0]}" >&2
        exit 1
      fi
    }

    cmd="''${1:-ls}"
    case "$cmd" in
      ls|list)
        rex_cmd ls
        echo ""
        echo "Rex socket: ${rexSock}"
        echo "Remote endpoint: ssh://jaylen@server.netbird.selfhosted${rexSock}"
        ;;
      logs|capture)
        sid="$(pick_session "''${2:-}")"
        rex_cmd capture -s "$sid" --trim
        ;;
      send)
        shift
        if [ "$#" -eq 0 ]; then
          echo "Usage: sock send [session] -- <command...>" >&2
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
        sid="$(pick_session "$target")"
        text="$*"
        rex_cmd send -s "$sid" "$text"
        rex_cmd send-key -s "$sid" enter
        ;;
      -h|--help|help)
        cat <<'EOF'
    Usage:
      sock [ls]                          List active Minecraft Rex sessions
      sock logs [session]                Print console scrollback for a session
      sock send [session] -- <cmd...>    Send a command to a Minecraft console
      sock <session>                     Print recent console lines for a session

    Interactive console: connect with rex-rune to the "Minecraft" host
      (ssh://jaylen@server.netbird.selfhosted${rexSock})
    EOF
        ;;
      *)
        sid="$(pick_session "$cmd")"
        rex_cmd capture -s "$sid" --trim | ${pkgs.coreutils}/bin/tail -n 50
        ;;
    esac
  '';
in
{
  config = lib.mkIf mcCfg.enable {
    environment.systemPackages = [ sockScript ];

    # Shared persistent Rex server dedicated to Minecraft server consoles.
    # Members of the `minecraft` group (including `jaylen`) can attach over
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
