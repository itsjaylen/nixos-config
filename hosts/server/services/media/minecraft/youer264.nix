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

  # Helper for declarative mods, plugins, and datapacks.
  # Accepts any `pkgs.fetchurl` arguments plus `enable ? true` to toggle entries cleanly.
  mkEntry = args: {
    enable = args.enable or true;
    drv = pkgs.fetchurl (builtins.removeAttrs args [ "enable" ]);
  };

  enabled = attrs: lib.mapAttrs (_: v: v.drv) (lib.filterAttrs (_: v: v.enable) attrs);

  # Declarative NeoForge 26.4 mods (set `enable = false;` to disable without removing):
  mods = {
    # "example-mod.jar" = mkEntry {
    #   enable = true;
    #   url = "...";
    #   sha512 = "...";
    # };
  };

  # Declarative Paper/Bukkit plugins (set `enable = false;` to disable without removing):
  plugins = {
    "tcpshield.jar" = mkEntry {
      enable = false;
      url = "https://github.com/TCPShield/RealIP/releases/download/2.8.1/TCPShield-2.8.1.jar";
      sha512 = "sha512-wB4COs8nDOBXyZJap5c8X4L2GcnXmcln+bIs/jTt4XJAY/ETU7FwzpsOfFbXnVEXM6SBf/NiJMRnKJ9MgTUzKw==";
    };
  };

  # Declarative world datapacks (set `enable = false;` to disable without removing):
  datapacks = {
    # "example-datapack.zip" = mkEntry {
    #   enable = true;
    #   name = "example-datapack.zip"; # needed if URL has spaces or special characters
    #   url = "...";
    #   sha512 = "...";
    # };
  };

  # Always provide a real mods/ directory even when `mods` has no enabled entries.
  modsDir = pkgs.linkFarm "youer264-mods" (enabled mods);
in
{
  imports = [
    ./youer-build.nix
  ];

  services.minecraft-servers.servers.youer264 = {
    enable = true;
    package = youer264Package;
    jvmOpts = "-Xms4G -Xmx8G";

    serverProperties = {
      server-port = 25566;
      motd = "Modded Youer 26.4...";
      enforce-secure-profile = false;
      text-filtering-config = "";
      difficulty = "hard";
      render-distance = 25;
    };

    symlinks = {
      "mods" = "${modsDir}";
    }
    // lib.mapAttrs' (name: lib.nameValuePair "plugins/${name}") (enabled plugins)
    // lib.mapAttrs' (name: lib.nameValuePair "world/datapacks/${name}") (enabled datapacks);
  };

  systemd.services.minecraft-server-youer264 = {
    startLimitIntervalSec = lib.mkForce 0;
    serviceConfig = {
      Restart = lib.mkForce "always";
      RestartSec = "5s";
    };
  };
}
