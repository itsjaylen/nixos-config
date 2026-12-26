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
    "freedomchat.jar" = mkEntry {
      url = "https://cdn.modrinth.com/data/MubyTbnA/versions/aZLwxxrt/FreedomChat-Paper-1.7.12.jar";
      sha512 = "8a44793d508e3c5c4210a621357b5474babc47aa19dcb7872d5f41d4a8cc99f3d7a92613921851ea27c16541f1ca0c2bf3a87016701ad9705c43b164cfd3f19b";
    };
    "viaversion.jar" = mkEntry {
      url = "https://cdn.modrinth.com/data/P1OZGk5p/versions/yap6CnHG/ViaVersion-5.13.3-SNAPSHOT.jar";
      sha512 = "b7978af56628ff3e1be0841bcda170a5e66a584cf1921060cb877f6dbabd45b412272bc628ff32b82fae1485905f5e7cf624407ef48a18b64aad06718e24dc57";
    };
    "viabackwards.jar" = mkEntry {
      url = "https://cdn.modrinth.com/data/NpvuJQoq/versions/O8EZdb5u/ViaBackwards-5.13.3-SNAPSHOT.jar";
      sha512 = "ba1e29be33c361776ec6ff11d8086db1d796ae399b754bf093ec8db81844dfc7a7efffd200124d22bcfdcbe647b4a962473ed8b7dad70b2ed41753e7868a3c77";
    };
    "all-in-one-veinminer.jar" = mkEntry {
      url = "https://cdn.modrinth.com/data/nUay74Bn/versions/NbJBoTI7/all-in-one-veinminer-treefeller-1.1.8.1.jar";
      sha512 = "004fe8b0c4a4affc945cb8def30d1329fd6dd0add18d136b34419989cffc18cfb2a2ae6fa45ead093488d71a37c44b6581308d6c107aa77bf67d4c9124874b29";
    };
    "auraskills.jar" = mkEntry {
      url = "https://cdn.modrinth.com/data/uDdZAVls/versions/SBBKhB53/AuraSkills-2.4.2.jar";
      sha512 = "378671a5529b8a294aa000291b5004e3e31af6da4738b6fb0f377e1cf1d13f687082758afc8ea66595a406b43f907aa0073027c671a3e6ca510d00961dec2e41";
    };
    "imageframe.jar" = mkEntry {
      url = "https://cdn.modrinth.com/data/lJFOpcEj/versions/mrtB9T1R/ImageFrame-2026.1.7.0.jar";
      sha512 = "64df8e91d359b9ade4dc2342d201a49afaf0c47a440eba6c4cab59172c768ca79d724d65c9357e10b45a55281f7b714585a9821e57c733c2f173d42c27809601";
    };
    # Paper plugin wrappers for Jodek's packs register AdventureComponent-titled
    # embedded datapacks, which crashes Youer's NeoForge ResourcePackLoader before
    # CraftRegistry initializes; use the datapack .zips below instead.
    "lib-5555ff.jar" = mkEntry {
      enable = false;
      url = "https://cdn.modrinth.com/data/Lr1LVAwO/versions/tncU28we/lib-5555ff-v1.4.2-paper.jar";
      sha512 = "69b0c8c6219f00a0f481f94e5310b1fb58da2baf0a80237bdadfd819e36bb4e9665583799db79dc11c8ae65774a0bd0d2b4ee89e960ec2ab98860811a266d9a2";
    };
    "mob-heads.jar" = mkEntry {
      enable = false;
      url = "https://cdn.modrinth.com/data/82uI0waE/versions/eNSkmzYg/mob-heads-v5.6.1-paper.jar";
      sha512 = "b15bfe7616f4bfd7112405753376aa91477ad757a8e948b43e944a5559654c450e00a5f7fccfe0a6574677b2e591215d325c66e8f662b5cfcf49855b5105b545";
    };
  };

  # Declarative world datapacks (set `enable = false;` to disable without removing):
  datapacks = {
    "5555ff-lib.zip" = mkEntry {
      url = "https://cdn.modrinth.com/data/Lr1LVAwO/versions/FgnWUQee/5555ff-lib-v1.4.2.zip";
      sha512 = "b767b833937819e1b9a2d00a4574b285e017ae78dae22be29c498450d7cffa3db80b9df09a7b90aebe44b0ce3e21f43f5947c31342feb0cb62fef35f22933ffa";
    };
    "mob-heads.zip" = mkEntry {
      url = "https://cdn.modrinth.com/data/82uI0waE/versions/lJ3I6L0P/mob-heads-v5.6.1.zip";
      sha512 = "7962af6f7dbf7c79f2f005e6b0f1b95ff15a371133f5d28ea901222aa0f93e8285b7247a04354e2bff16143e75299d147d56059d4b485b7df71a230f3013a22c";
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
    "guns-plus-plus.zip" = mkEntry {
      enable = false;
      url = "https://cdn.modrinth.com/data/kdch0Jxf/versions/I5EzZYoR/guns26-4v0-dp.zip";
      sha512 = "bc1b78995c75b548f618a68c3af6d75e27cebcb0a139e8d174b1b577d7487e46f0072fb98ed63fbd9d218cb2a6af85367896c3c57230768eb736a25d19679591";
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
      # Guns++ resource pack (re-enable alongside datapacks."guns-plus-plus.zip")
      # resource-pack = "https://cdn.modrinth.com/data/kdch0Jxf/versions/I5EzZYoR/guns26-4v0-rp.zip";
      # resource-pack-sha1 = "bc0cfb25b542a348c1aade3840fcef9c0c05c0b9";
      # require-resource-pack = false;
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
