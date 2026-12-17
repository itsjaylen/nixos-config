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
    "spark.jar" = mkEntry {
      url = "https://cdn.modrinth.com/data/l6YH9Als/versions/33THs9xx/spark-1.10.201-neoforge.jar";
      sha512 = "0611f72e924a6941214bd8214f9613c922f3b469d88697bed32c2150f286b931f969dc1edbe774f897cebe1e3ccdc27b3d9f53459a06c162d4c97b9bafdd127d";
    };
  };

  # Declarative Paper/Bukkit plugins (set `enable = false;` to disable without removing):
  plugins = {
    "tcpshield.jar" = mkEntry {
      enable = false;
      url = "https://github.com/TCPShield/RealIP/releases/download/2.8.1/TCPShield-2.8.1.jar";
      sha512 = "sha512-wB4COs8nDOBXyZJap5c8X4L2GcnXmcln+bIs/jTt4XJAY/ETU7FwzpsOfFbXnVEXM6SBf/NiJMRnKJ9MgTUzKw==";
    };
    "nochatreports.jar" = mkEntry {
      url = "https://cdn.modrinth.com/data/XRJBgd3p/versions/4f2MN2uC/NoChatReports-2.7.9.jar";
      sha512 = "sha512-Wi/WK8in2hdxwNzkhp7A0/IbrZDo5iHbFJFXcznJ0mJqehSbiew6xnXYhYnrljSkr04Bs8WAkBOYQ3jWF101MA==";
    };
    "viaversion.jar" = mkEntry {
      url = "https://cdn.modrinth.com/data/P1OZGk5p/versions/e0mLzqqD/ViaVersion-5.13.1-SNAPSHOT.jar";
      sha512 = "e5dcd8c201a3e50c8dd7a53ed28ad835da963712b734a93f30a74cf45785fe77cc982000165b74d32846d5dc838124e8955fe494a5ffd42479018e1a67a8f0dd";
    };
    "viabackwards.jar" = mkEntry {
      url = "https://cdn.modrinth.com/data/NpvuJQoq/versions/LXAcsvtV/ViaBackwards-5.13.0.jar";
      sha512 = "d4eafb0f69c1d342dc88b56779526faf92c0873ed801b5d87f342d62eab3eecf81c4e658650a9ddd61e2854a0f8480675b1b7c7ca70d66e145fb7addb8a269d8";
    };
    "all-in-one-veinminer.jar" = mkEntry {
      url = "https://cdn.modrinth.com/data/nUay74Bn/versions/NbJBoTI7/all-in-one-veinminer-treefeller-1.1.8.1.jar";
      sha512 = "004fe8b0c4a4affc945cb8def30d1329fd6dd0add18d136b34419989cffc18cfb2a2ae6fa45ead093488d71a37c44b6581308d6c107aa77bf67d4c9124874b29";
    };
    "auraskills.jar" = mkEntry {
      url = "https://cdn.modrinth.com/data/uDdZAVls/versions/hALUURBn/AuraSkills-2.4.1.jar";
      sha512 = "de7faa77740ef6518c7d13f09f9ae68c27cb8cd3d1675982daf455a4af08ed556f3acf55d229e1ea9ebef3bc19e153e001e1aa32346f08f3ad366631e5921379";
    };
    "imageframe.jar" = mkEntry {
      url = "https://cdn.modrinth.com/data/lJFOpcEj/versions/6krhHOy4/ImageFrame-2026.1.6.0.jar";
      sha512 = "ac4ff0eba72ebdfcf4fa93a4075a97071cb3d2201d60a441d5baa71d073aa27d247fc1a4c4b6d9422a9039a8f1b5a9c16b1e84418cfb03c17082987159714520";
    };
    # Paper plugin wrappers for Jodek's packs register AdventureComponent-titled
    # embedded datapacks, which crashes Youer's NeoForge ResourcePackLoader before
    # CraftRegistry initializes; use the datapack .zips below instead.
    "lib-5555ff.jar" = mkEntry {
      enable = false;
      url = "https://cdn.modrinth.com/data/Lr1LVAwO/versions/eXu2I7pp/lib-5555ff-v1.4.1-paper.jar";
      sha512 = "a8a235447c21aab94018150d7386373809765719fdb5137f26f3b4947e98af9fe78f8a4aacbbd55c35b4d194e926575467b85468a41d393451e2907608b92f11";
    };
    "mob-heads.jar" = mkEntry {
      enable = false;
      url = "https://cdn.modrinth.com/data/82uI0waE/versions/MysVJQn4/mob-heads-v5.6.0-paper.jar";
      sha512 = "a6c497d70972b673e804a5589179520438a00ca3673548c99b5adfc0fd85d579f7eb28d1ac92c84b4a3973e98b3850f30b28ee57e645afac6f3847bcd73b887d";
    };
  };

  # Declarative world datapacks (set `enable = false;` to disable without removing):
  datapacks = {
    "5555ff-lib.zip" = mkEntry {
      url = "https://cdn.modrinth.com/data/Lr1LVAwO/versions/ufk1gZEw/5555ff-lib-v1.4.1.zip";
      sha512 = "74a17e9b8fffbf402d3ead2a33aaa1528f6980eb5bc5cd78ea7d77172ddd4ec4c118a72faddfbe5525cde970bed0366d7ddc81f60536e05e36aaa2b6ca2d96a5";
    };
    "mob-heads.zip" = mkEntry {
      url = "https://cdn.modrinth.com/data/82uI0waE/versions/h0pMis7G/mob-heads-v5.6.0.zip";
      sha512 = "ba84be35bbcc24a4890fea02e7b62f6895836fde1c90a259cff0e892a5c82142b3a72aeeeb8d2bd37481f35f1d97b5ec3f07878c7260c8e7a0545cb9df1deafe";
    };
    "sleep.zip" = mkEntry {
      url = "https://cdn.modrinth.com/data/WTzuSu8P/versions/VLuNTtf8/sleep-v4.5.2.zip";
      sha512 = "0fd0a663bcd0d3ecf94e0eb0559edc39a6b2f4156d05fe0fd2c6b95ece9a7bd513f3c858118a49d41a557f1b7510ba6b8ebd3aaf463980c62c06da9cf5303400";
    };
    "blazeandcaves-advancements-pack.zip" = mkEntry {
      name = "blazeandcaves-advancements-pack-1.22.zip";
      url = "https://cdn.modrinth.com/data/VoVJ47kN/versions/99e3p9b2/BlazeandCave%27s%20Advancements%20Pack%201.22.zip";
      sha512 = "4b8d55bc66c04800023a0502c3d804b4a2c1bb894e5c636f14be2ff859f890132d53d083c62f499cc8721874e1779059b96a1447a6208c429e66c47d711a3ba2";
    };
    "all-the-furniture.zip" = mkEntry {
      name = "all-the-furniture-26.4.zip";
      url = "https://cdn.modrinth.com/data/Ts025xiW/versions/bKVvlmwA/All%20The%20Furniture.zip";
      sha512 = "326f05fb445ebab78758d400484fa0e1721ac6dd846d53029c8cc13afc3127b3fc8ef5de2e06b064a5ec6b0e8459932f5740b1a3796f8bc36bb743e532bc7584";
    };
    "furnicraft.zip" = mkEntry {
      url = "https://cdn.modrinth.com/data/7OgRKPcG/versions/PIEajLd4/furnicraft-v7.8.zip";
      sha512 = "1581b1be5dff88b57e901728a0ea327987f87ee37728508f9bce275500f8d78e38b6863a5e14705774027050a33f61211e071286ae73367d2cd1ff2d421eb484";
    };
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
      white-list = false;
      enforce-whitelist = false;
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
