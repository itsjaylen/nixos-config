{ pkgs, lib, ... }:

let
  # Custom Youer server jar stored on the server at runtime so this flake evaluates
  # cleanly in pure mode (no --impure required, and builds work from any host).
  jarPath = "/srv/minecraft/jars/youer-26.3-5225c76a-server.jar";

  youerPackage = pkgs.writeShellScriptBin "minecraft-server" ''
    if [ ! -f ${lib.escapeShellArg jarPath} ]; then
      echo "youer: server jar not found at ${jarPath}" >&2
      exit 1
    fi
    exec ${pkgs.jdk25_headless}/bin/java "$@" -jar ${lib.escapeShellArg jarPath} nogui
  '';

  # Mods + plugins from packwiz.
  # Update packHash whenever the packwiz repo changes:
  #   nix-prefetch-url --unpack "http://192.168.50.188:3000/itsjaylen/youer-pack/raw/branch/main/pack.toml"
  #   nix hash convert --to sri --hash-algo sha256 <output>
  modpack = pkgs.fetchPackwizModpack {
    url = "http://192.168.50.188:3000/itsjaylen/youer-pack/raw/branch/main/pack.toml";
    packHash = "sha256-F4VjzOpKo8EelDRwIeOkSxG1BQcsS/dfLUmK8imBowU=";
  };
in
{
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

    # Copy plugins and configs at startup into real writable directories
    # (avoids IFD at eval time and lets plugins create data/config folders).
    extraStartPre = ''
      mkdir -p config plugins
      if [ -d "${modpack}/config" ]; then
        cp -r --no-preserve=mode,ownership "${modpack}/config/"* config/ 2>/dev/null || true
      fi
      if [ -d "${modpack}/plugins" ]; then
        cp -f --no-preserve=mode,ownership "${modpack}/plugins/"*.jar plugins/ 2>/dev/null || true
      fi
    '';
  };
}
