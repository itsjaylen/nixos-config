{ pkgs, ... }:

let
  mkYouerUpdate =
    {
      name,
      defaultBranch,
      defaultSrc,
      defaultOut,
      service,
    }:
    pkgs.writeShellApplication {
      inherit name;

      runtimeInputs = with pkgs; [
        jdk25
        jdk21
        git
        coreutils
        findutils
        gnugrep
        systemd
      ];

      text = ''
      SRC_DIR="''${YOUER_SRC:-${defaultSrc}}"
      OUT_DIR="''${YOUER_OUT:-${defaultOut}}"
      BRANCH="''${YOUER_BRANCH:-${defaultBranch}}"
      REPO_URL="''${YOUER_REPO:-https://github.com/MohistMC/Youer.git}"
      KEEP="''${YOUER_KEEP:-3}"
      GRADLE_HEAP="''${YOUER_GRADLE_HEAP:-6G}"
      SERVICE="${service}"

      usage() {
        cat <<'EOF'
      Usage:
        ${name} [build] [--no-pull] [--force] [--restart]
        ${name} status
        ${name} rollback [jar-or-commit]

      Commands:
        build (default)   Fetch/pull upstream Youer, compile if commit not yet built,
                          deploy to ${defaultOut}, update current.jar symlink,
                          and prune older jars.
        status            Show active jar, retained jars, git revision, and service state.
        rollback [target] Point current.jar at the previous jar (or a matching jar/hash).

      Options:
        --no-pull         Build the currently checked-out commit without running git pull.
        --force           Recompile even if a jar for the current commit already exists.
        --restart         Restart ${service} after updating current.jar.
        -h, --help        Show this help message.

      Environment overrides:
        YOUER_SRC         Git clone path (default: ${defaultSrc})
        YOUER_OUT         Output directory (default: ${defaultOut})
        YOUER_BRANCH      Upstream branch (default: ${defaultBranch})
        YOUER_KEEP        Number of built jars to retain (default: 3)
        YOUER_GRADLE_HEAP Gradle JVM max heap (default: 6G)
      EOF
      }

      atomic_link() {
        local target_name="$1"
        local tmp_link="$OUT_DIR/.current.jar.tmp.$$"
        ln -sfn "$target_name" "$tmp_link"
        mv -Tf "$tmp_link" "$OUT_DIR/current.jar"
        echo "==> linked $OUT_DIR/current.jar -> $target_name"
      }

      current_target() {
        if [ -L "$OUT_DIR/current.jar" ]; then
          basename "$(readlink -f "$OUT_DIR/current.jar")"
        fi
      }

      maybe_restart() {
        local do_restart="$1"
        if [ "$do_restart" -eq 1 ]; then
          echo "==> restarting $SERVICE"
          sudo systemctl restart "$SERVICE"
        else
          echo "==> server not restarted (pass --restart, or run: sudo systemctl restart $SERVICE)"
        fi
      }

      prune_old_jars() {
        local active
        active="$(current_target || true)"

        mapfile -t jars < <(
          find "$OUT_DIR" -maxdepth 1 -type f -name 'youer-*-server.jar' -printf '%T@ %f\n' \
            | sort -rn \
            | cut -d' ' -f2-
        )

        local count=0
        for jar in "''${jars[@]}"; do
          count=$((count + 1))
          if [ "$count" -le "$KEEP" ] || [ "$jar" = "$active" ]; then
            continue
          fi
          echo "==> pruning old jar: $jar"
          rm -f "$OUT_DIR/$jar"
        done
      }

      cmd_status() {
        local active
        active="$(current_target || true)"
        echo "Active jar: ''${active:-<none>}"
        echo "Jars in $OUT_DIR:"
        if [ -d "$OUT_DIR" ]; then
          find "$OUT_DIR" -maxdepth 1 -type f -name 'youer-*-server.jar' -printf '%TY-%Tm-%Td %TH:%TM  %f\n' \
            | sort -r \
            | while IFS= read -r line; do
                if [ -n "$active" ] && [[ "$line" == *"  $active" ]]; then
                  echo "  * $line (active)"
                else
                  echo "    $line"
                fi
              done
        fi

        if [ -d "$SRC_DIR/.git" ]; then
          local local_head remote_head
          local_head="$(git -C "$SRC_DIR" rev-parse --short=8 HEAD)"
          echo "Local repo ($SRC_DIR): $local_head ($(git -C "$SRC_DIR" log -1 --format=%s))"
          remote_head="$(git -C "$SRC_DIR" ls-remote origin "refs/heads/$BRANCH" 2>/dev/null | cut -c1-8 || true)"
          if [ -n "$remote_head" ]; then
            if [ "$local_head" = "$remote_head" ]; then
              echo "Upstream origin/$BRANCH: $remote_head (up to date)"
            else
              echo "Upstream origin/$BRANCH: $remote_head (update available)"
            fi
          fi
        else
          echo "Local repo ($SRC_DIR): not cloned yet"
        fi

        echo "Service ($SERVICE): $(systemctl is-active "$SERVICE" 2>/dev/null || true)"
      }

      cmd_rollback() {
        local query="''${1:-}"
        local do_restart="''${2:-0}"
        local active
        active="$(current_target || true)"

        mapfile -t jars < <(
          find "$OUT_DIR" -maxdepth 1 -type f -name 'youer-*-server.jar' -printf '%T@ %f\n' \
            | sort -rn \
            | cut -d' ' -f2-
        )

        if [ "''${#jars[@]}" -eq 0 ]; then
          echo "error: no jars found in $OUT_DIR" >&2
          exit 1
        fi

        local chosen=""
        if [ -z "$query" ]; then
          for jar in "''${jars[@]}"; do
            if [ "$jar" != "$active" ]; then
              chosen="$jar"
              break
            fi
          done
          if [ -z "$chosen" ]; then
            echo "error: no previous jar available to roll back to (active: ''${active:-none})" >&2
            exit 1
          fi
        else
          local matches=()
          for jar in "''${jars[@]}"; do
            if [[ "$jar" == "$query" || "$jar" == *"$query"* ]]; then
              matches+=("$jar")
            fi
          done
          if [ "''${#matches[@]}" -eq 0 ]; then
            echo "error: no jar matching '$query' in $OUT_DIR" >&2
            exit 1
          elif [ "''${#matches[@]}" -gt 1 ]; then
            echo "error: ambiguous target '$query'; matches:" >&2
            printf '  %s\n' "''${matches[@]}" >&2
            exit 1
          fi
          chosen="''${matches[0]}"
        fi

        atomic_link "$chosen"
        maybe_restart "$do_restart"
      }

      cmd_build() {
        local no_pull="$1"
        local force="$2"
        local do_restart="$3"

        mkdir -p "$OUT_DIR"

        if [ ! -d "$SRC_DIR/.git" ]; then
          echo "==> cloning $REPO_URL (branch $BRANCH) -> $SRC_DIR"
          mkdir -p "$(dirname "$SRC_DIR")"
          git clone --branch "$BRANCH" "$REPO_URL" "$SRC_DIR"
        elif [ "$no_pull" -eq 0 ]; then
          # DiffPatch writes untracked patch rejects here when an upstream build fails.
          rm -rf "$SRC_DIR/rejects"
          if [ -n "$(git -C "$SRC_DIR" status --porcelain)" ]; then
            echo "error: $SRC_DIR has uncommitted changes; clean it or pass --no-pull" >&2
            git -C "$SRC_DIR" status -s >&2
            exit 1
          fi
          echo "==> updating $SRC_DIR from origin/$BRANCH"
          git -C "$SRC_DIR" fetch origin "$BRANCH"
          git -C "$SRC_DIR" checkout "$BRANCH"
          git -C "$SRC_DIR" pull --ff-only origin "$BRANCH"
        fi

        local commit
        commit="$(git -C "$SRC_DIR" rev-parse --short=8 HEAD)"
        echo "==> target commit: $commit ($(git -C "$SRC_DIR" log -1 --format=%s))"

        if [ "$force" -eq 0 ]; then
          local existing
          existing="$(find "$OUT_DIR" -maxdepth 1 -type f -name "youer-*-''${commit}-server.jar" -printf '%f\n' | head -n1 || true)"
          if [ -n "$existing" ]; then
            echo "==> already built: $OUT_DIR/$existing (pass --force to rebuild)"
            if [ "$(current_target || true)" != "$existing" ]; then
              atomic_link "$existing"
              maybe_restart "$do_restart"
            else
              echo "==> current.jar already points to $existing"
            fi
            return 0
          fi
        fi

        if [ ! -f "$SRC_DIR/gradlew" ]; then
          echo "error: $SRC_DIR/gradlew missing" >&2
          exit 1
        fi

        export JAVA_HOME="${pkgs.jdk25}/lib/openjdk"
        export GRADLE_OPTS="-Xmx''${GRADLE_HEAP} -XX:+UseG1GC"

        local gradle_args=(
          "--no-daemon"
          "-Dorg.gradle.jvmargs=-Xmx''${GRADLE_HEAP} -XX:+UseG1GC"
          "-Porg.gradle.java.installations.paths=${pkgs.jdk25},${pkgs.jdk21}"
          "-Porg.gradle.java.installations.auto-detect=false"
          "-Porg.gradle.java.installations.auto-download=false"
        )

        echo "==> JDK 25: ${pkgs.jdk25}"
        echo "==> JDK 21: ${pkgs.jdk21}"
        echo "==> Gradle heap: $GRADLE_HEAP"

        (
          cd "$SRC_DIR"
          echo "==> sh ./gradlew setup"
          sh ./gradlew setup "''${gradle_args[@]}"

          echo "==> sh ./gradlew youerJar"
          sh ./gradlew youerJar "''${gradle_args[@]}"
        )

        local built_jar
        built_jar="$(
          find "$SRC_DIR/projects/youer/build/libs" -maxdepth 1 -type f -name "youer-*-''${commit}-server.jar" -printf '%T@ %p\n' 2>/dev/null \
            | sort -rn \
            | head -n1 \
            | cut -d' ' -f2- || true
        )"
        if [ -z "$built_jar" ]; then
          built_jar="$(
            find "$SRC_DIR/projects/youer/build/libs" -maxdepth 1 -type f -name 'youer-*-server.jar' -printf '%T@ %p\n' 2>/dev/null \
              | sort -rn \
              | head -n1 \
              | cut -d' ' -f2- || true
          )"
        fi
        if [ -z "$built_jar" ]; then
          echo "error: no youer-*-server.jar produced under projects/youer/build/libs/" >&2
          exit 1
        fi

        local jar_name tmp_dest final_dest
        jar_name="$(basename "$built_jar")"
        tmp_dest="$OUT_DIR/.''${jar_name}.tmp.$$"
        final_dest="$OUT_DIR/$jar_name"

        install -m 0644 "$built_jar" "$tmp_dest"
        mv -f "$tmp_dest" "$final_dest"
        echo "==> installed $final_dest"

        atomic_link "$jar_name"
        prune_old_jars
        maybe_restart "$do_restart"
      }

      CMD="build"
      NO_PULL=0
      FORCE=0
      DO_RESTART=0
      POSITIONAL=()

      while [ "$#" -gt 0 ]; do
        case "$1" in
          build|status|rollback)
            CMD="$1"
            shift
            ;;
          --no-pull)
            NO_PULL=1
            shift
            ;;
          --force)
            FORCE=1
            shift
            ;;
          --restart)
            DO_RESTART=1
            shift
            ;;
          -h|--help)
            usage
            exit 0
            ;;
          -*)
            echo "error: unknown flag: $1" >&2
            usage >&2
            exit 1
            ;;
          *)
            POSITIONAL+=("$1")
            shift
            ;;
        esac
      done

      case "$CMD" in
        build)
          cmd_build "$NO_PULL" "$FORCE" "$DO_RESTART"
          ;;
        status)
          cmd_status
          ;;
        rollback)
          cmd_rollback "''${POSITIONAL[0]:-}" "$DO_RESTART"
          ;;
      esac
    '';
  };

  youerUpdate = mkYouerUpdate {
    name = "youer-update";
    defaultBranch = "26.3";
    defaultSrc = "$HOME/jars/Youer";
    defaultOut = "/srv/minecraft/jars";
    service = "minecraft-server-youer.service";
  };

  youer264Update = mkYouerUpdate {
    name = "youer264-update";
    defaultBranch = "26.4";
    defaultSrc = "$HOME/jars/Youer-26.4";
    defaultOut = "/srv/minecraft/jars/26.4";
    service = "minecraft-server-youer264.service";
  };
in
{
  environment.systemPackages = [
    youerUpdate
    youer264Update
  ];

  systemd.tmpfiles.rules = [
    "d /srv/minecraft/jars 0775 jaylen minecraft -"
    "d /srv/minecraft/jars/26.4 0775 jaylen minecraft -"
  ];
}
