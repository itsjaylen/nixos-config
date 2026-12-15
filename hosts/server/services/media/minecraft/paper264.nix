{ lib, pkgs, ... }:

{
  services.minecraft-servers.servers.paper264 = {
    enable = true;
    package = pkgs.paperServers.paper-26_4;
    jvmOpts = "-Xms4G -Xmx8G";

    serverProperties = {
      server-port = 25565;
      motd = "Paper 26.4";
      white-list = false;
      enforce-whitelist = false;
      enforce-secure-profile = false;
      text-filtering-config = "";
      difficulty = "hard";
      render-distance = 25;
    };

    symlinks = {
      "plugins/tcpshield.jar" = pkgs.fetchurl {
        url = "https://github.com/TCPShield/RealIP/releases/download/2.8.1/TCPShield-2.8.1.jar";
        sha512 = "sha512-wB4COs8nDOBXyZJap5c8X4L2GcnXmcln+bIs/jTt4XJAY/ETU7FwzpsOfFbXnVEXM6SBf/NiJMRnKJ9MgTUzKw==";
      };
      "plugins/nochatreports.jar" = pkgs.fetchurl {
        url = "https://cdn.modrinth.com/data/XRJBgd3p/versions/4f2MN2uC/NoChatReports-2.7.9.jar";
        sha512 = "sha512-Wi/WK8in2hdxwNzkhp7A0/IbrZDo5iHbFJFXcznJ0mJqehSbiew6xnXYhYnrljSkr04Bs8WAkBOYQ3jWF101MA==";
      };
      "plugins/viaversion.jar" = pkgs.fetchurl {
        url = "https://cdn.modrinth.com/data/P1OZGk5p/versions/e0mLzqqD/ViaVersion-5.13.1-SNAPSHOT.jar";
        sha512 = "e5dcd8c201a3e50c8dd7a53ed28ad835da963712b734a93f30a74cf45785fe77cc982000165b74d32846d5dc838124e8955fe494a5ffd42479018e1a67a8f0dd";
      };
      "plugins/viabackwards.jar" = pkgs.fetchurl {
        url = "https://cdn.modrinth.com/data/NpvuJQoq/versions/LXAcsvtV/ViaBackwards-5.13.0.jar";
        sha512 = "d4eafb0f69c1d342dc88b56779526faf92c0873ed801b5d87f342d62eab3eecf81c4e658650a9ddd61e2854a0f8480675b1b7c7ca70d66e145fb7addb8a269d8";
      };
      "plugins/all-in-one-veinminer.jar" = pkgs.fetchurl {
        url = "https://cdn.modrinth.com/data/nUay74Bn/versions/NbJBoTI7/all-in-one-veinminer-treefeller-1.1.8.1.jar";
        sha512 = "004fe8b0c4a4affc945cb8def30d1329fd6dd0add18d136b34419989cffc18cfb2a2ae6fa45ead093488d71a37c44b6581308d6c107aa77bf67d4c9124874b29";
      };
      "plugins/auraskills.jar" = pkgs.fetchurl {
        url = "https://cdn.modrinth.com/data/uDdZAVls/versions/hALUURBn/AuraSkills-2.4.1.jar";
        sha512 = "de7faa77740ef6518c7d13f09f9ae68c27cb8cd3d1675982daf455a4af08ed556f3acf55d229e1ea9ebef3bc19e153e001e1aa32346f08f3ad366631e5921379";
      };
      "plugins/lib-5555ff.jar" = pkgs.fetchurl {
        url = "https://cdn.modrinth.com/data/Lr1LVAwO/versions/eXu2I7pp/lib-5555ff-v1.4.1-paper.jar";
        sha512 = "a8a235447c21aab94018150d7386373809765719fdb5137f26f3b4947e98af9fe78f8a4aacbbd55c35b4d194e926575467b85468a41d393451e2907608b92f11";
      };
      "plugins/mob-heads.jar" = pkgs.fetchurl {
        url = "https://cdn.modrinth.com/data/82uI0waE/versions/MysVJQn4/mob-heads-v5.6.0-paper.jar";
        sha512 = "a6c497d70972b673e804a5589179520438a00ca3673548c99b5adfc0fd85d579f7eb28d1ac92c84b4a3973e98b3850f30b28ee57e645afac6f3847bcd73b887d";
      };
      "world/datapacks/blazeandcaves-advancements-pack.zip" = pkgs.fetchurl {
        name = "blazeandcaves-advancements-pack-1.22.zip";
        url = "https://cdn.modrinth.com/data/VoVJ47kN/versions/99e3p9b2/BlazeandCave%27s%20Advancements%20Pack%201.22.zip";
        sha512 = "4b8d55bc66c04800023a0502c3d804b4a2c1bb894e5c636f14be2ff859f890132d53d083c62f499cc8721874e1779059b96a1447a6208c429e66c47d711a3ba2";
      };
      "world/datapacks/all-the-furniture.zip" = pkgs.fetchurl {
        name = "all-the-furniture-26.4.zip";
        url = "https://cdn.modrinth.com/data/Ts025xiW/versions/bKVvlmwA/All%20The%20Furniture.zip";
        sha512 = "326f05fb445ebab78758d400484fa0e1721ac6dd846d53029c8cc13afc3127b3fc8ef5de2e06b064a5ec6b0e8459932f5740b1a3796f8bc36bb743e532bc7584";
      };
      "world/datapacks/furnicraft.zip" = pkgs.fetchurl {
        url = "https://cdn.modrinth.com/data/7OgRKPcG/versions/PIEajLd4/furnicraft-v7.8.zip";
        sha512 = "1581b1be5dff88b57e901728a0ea327987f87ee37728508f9bce275500f8d78e38b6863a5e14705774027050a33f61211e071286ae73367d2cd1ff2d421eb484";
      };
    };
  };

  systemd.services.minecraft-server-paper264 = {
    startLimitIntervalSec = lib.mkForce 0;
    serviceConfig = {
      Restart = lib.mkForce "always";
      RestartSec = "5s";
    };
  };
}
