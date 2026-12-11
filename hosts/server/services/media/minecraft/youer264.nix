{ pkgs, lib, ... }:

let
  # Custom Youer 26.4 server jar managed via `youer264-update` (symlink to latest built jar).
  # Stored on the server at runtime so this flake evaluates cleanly in pure mode.
  jarPath = "/srv/minecraft/jars/26.4/current.jar";

  youer264Package = pkgs.writeShellScriptBin "minecraft-server" ''
    if [ ! -f ${lib.escapeShellArg jarPath} ]; then
      echo "youer264: server jar not found at ${jarPath}" >&2
      echo "youer264: run 'youer264-update' to build and link the latest Youer 26.4 jar" >&2
      exit 1
    fi
    exec ${pkgs.jdk25_headless}/bin/java "$@" -jar ${lib.escapeShellArg jarPath} nogui
  '';

  # Mods + plugins from packwiz.
  # Update via /home/jaylen/youer264-pack/sync-pack.sh (commits, pushes, and updates packHash).
  modpack = pkgs.fetchPackwizModpack {
    url = "http://192.168.50.188:3000/itsjaylen/youer264-pack/raw/branch/main/pack.toml";
    packHash = "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=";
  };

  # Always provide a real mods/ directory even when the pack has no mods yet.
  modsDir = pkgs.runCommand "youer264-mods" { } ''
    mkdir -p "$out"
    if [ -d "${modpack}/mods" ]; then
      ln -s "${modpack}/mods/"* "$out/" 2>/dev/null || true
    fi
  '';
in
{
  imports = [
    ./youer-build.nix
  ];

  services.minecraft-servers.servers.youer264 = {
    enable = true;
    package = youer264Package;
    jvmOpts = "-Xms4G -Xmx4G";

    serverProperties = {
      server-port = 25566;
      motd = "Modded Youer 26.4...";
      enforce-secure-profile = false;
      difficulty = "hard";
      render-distance = 25;
    };

    # Mods: symlinked. Read-only is fine — NeoForge doesn't write into mods/.
    symlinks = {
      "mods" = "${modsDir}";
    };

    # Seed configs without clobbering live edits, and sync plugin jars cleanly
    # (removing stale/upgraded plugin jars while preserving plugin data directories).
    extraStartPre = ''
      mkdir -p config plugins
      if [ -d "${modpack}/config" ]; then
        cp -rn --no-preserve=mode,ownership "${modpack}/config/"* config/ 2>/dev/null || true
      fi
      if [ -d "${modpack}/plugins" ]; then
        rm -f plugins/*.jar
        cp -f --no-preserve=mode,ownership "${modpack}/plugins/"*.jar plugins/ 2>/dev/null || true
      fi
    '';
  };
}
