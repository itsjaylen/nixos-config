{ pkgs, lib, ... }:

let
  # Custom Youer server jar managed via `youer-update` (symlink to latest built jar).
  # Stored on the server at runtime so this flake evaluates cleanly in pure mode.
  jarPath = "/srv/minecraft/jars/current.jar";

  youerPackage = pkgs.writeShellScriptBin "minecraft-server" ''
    if [ ! -f ${lib.escapeShellArg jarPath} ]; then
      echo "youer: server jar not found at ${jarPath}" >&2
      echo "youer: run 'youer-update' to build and link the latest Youer jar" >&2
      exit 1
    fi
    exec ${pkgs.jdk25_headless}/bin/java "$@" -jar ${lib.escapeShellArg jarPath} nogui
  '';

  # Mods + plugins from packwiz.
  # Update via /home/jaylen/youer-pack/sync-pack.sh (commits, pushes, and updates packHash).
  modpack = pkgs.fetchPackwizModpack {
    url = "http://192.168.50.188:3000/itsjaylen/youer-pack/raw/branch/main/pack.toml";
    packHash = "sha256-qMQmsCBJLCxSKbyUYZFjrik9Hklj1Z9Gawr+NWCfBLA=";
  };
in
{
  imports = [
    ./youer-build.nix
  ];

  services.minecraft-servers.servers.youer = {
    enable = true;
    package = youerPackage;
    jvmOpts = "-Xms4G -Xmx4G";

    serverProperties = {
      server-port = 25565;
      motd = "Modded youer...";
      enforce-secure-profile = false;
      difficulty = "hard";
      render-distance = 25;
    };

    # Mods: symlinked. Read-only is fine — NeoForge doesn't write into mods/.
    symlinks = {
      "mods" = "${modpack}/mods";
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
