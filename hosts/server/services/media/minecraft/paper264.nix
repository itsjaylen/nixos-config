{ lib, pkgs, ... }:

{
  services.minecraft-servers.servers.paper264 = {
    enable = true;
    package = pkgs.paperServers.paper-26_4.overrideAttrs {
      version = "26.4.1-build.73";
      src = pkgs.fetchurl {
        url = "https://fill-data.papermc.io/v1/objects/bf262fac68364d9cbbec6d89773d444a984867150084dcd3fd9727e279d8ed2c/paper-26.4.1-73.jar";
        sha256 = "bf262fac68364d9cbbec6d89773d444a984867150084dcd3fd9727e279d8ed2c";
      };
    };
    jvmOpts = "-Xms4G -Xmx8G";

    serverProperties = {
      server-port = 25565;
      motd = "Paper 26.4.1";
      white-list = false;
      enforce-whitelist = false;
      enforce-secure-profile = false;

      text-filtering-config = "";
      difficulty = "hard";
      render-distance = 25;
      # Guns++ resource pack (re-enable alongside world/datapacks/guns-plus-plus.zip)
      # resource-pack = "https://cdn.modrinth.com/data/kdch0Jxf/versions/I5EzZYoR/guns26-4v0-rp.zip";
      # resource-pack-sha1 = "bc0cfb25b542a348c1aade3840fcef9c0c05c0b9";
      # require-resource-pack = false;
    };

    symlinks = {
      "plugins/tcpshield.jar" = pkgs.fetchurl {
        url = "https://github.com/TCPShield/RealIP/releases/download/2.8.1/TCPShield-2.8.1.jar";
        sha512 = "sha512-wB4COs8nDOBXyZJap5c8X4L2GcnXmcln+bIs/jTt4XJAY/ETU7FwzpsOfFbXnVEXM6SBf/NiJMRnKJ9MgTUzKw==";
      };
      "plugins/freedomchat.jar" = pkgs.fetchurl {
        url = "https://cdn.modrinth.com/data/MubyTbnA/versions/aZLwxxrt/FreedomChat-Paper-1.7.12.jar";
        sha512 = "8a44793d508e3c5c4210a621357b5474babc47aa19dcb7872d5f41d4a8cc99f3d7a92613921851ea27c16541f1ca0c2bf3a87016701ad9705c43b164cfd3f19b";
      };
      "plugins/viaversion.jar" = pkgs.fetchurl {
        url = "https://cdn.modrinth.com/data/P1OZGk5p/versions/a5p10gdt/ViaVersion-5.13.3-SNAPSHOT.jar";
        sha512 = "809703a86d56b088bbe3b131a38bee714fa8766d36ebaf741c1f70c0447ebbf12dc7ce958d32601255580016df7b7788f3aadaf132159881d7acf9f61196d12a";
      };
      "plugins/viabackwards.jar" = pkgs.fetchurl {
        url = "https://cdn.modrinth.com/data/NpvuJQoq/versions/dEwi3U1a/ViaBackwards-5.13.2.jar";
        sha512 = "6ac2e023ece0e9b2d4a5400fe2ca48a899a5049b5a446e2bdcc0b4e3b9d5f7167b47e546f5ca755e54dbb3ae1265ecf85f75350c5da915bd7ff38fde3749c33b";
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
      "plugins/voicechat.jar" = pkgs.fetchurl {
        url = "https://cdn.modrinth.com/data/9eGKb6K1/versions/D1HSyonS/voicechat-bukkit-2.6.28.jar";
        sha512 = "bda63475d160b985beff48593efe4cb24d156109785a58abd91983e850f237e0283ffb9c122be73cef770787ee50065b06442b15381c3d83c9d2e1a2aa6d86e4";
      };
      "plugins/silktouchspawnerz.jar" = pkgs.fetchurl {
        url = "https://cdn.modrinth.com/data/sIH0YA3R/versions/308Z9BrF/SilkTouchSpawnerZ-1.2.jar";
        sha512 = "50c20a093c0b137eff5689a6fc73a5f2c13330dfed0c712b2dbdde46e4d980632a72961e6e1be33497579b30a2d2792b863118985472b5d583d27ec23caeb84b";
      };
      "plugins/sleep.jar" = pkgs.fetchurl {
        url = "https://cdn.modrinth.com/data/WTzuSu8P/versions/GRcU1E2f/sleep-v4.5.2-paper.jar";
        sha512 = "4e96f3a0f5f6a6b5ed50dca33777cc73aac3a7c26d7f34962b2036c7794df755f803240423cb818ff47c255228e717510ffb8fcf32b1a0b9a296f51e5e5ba4e5";
      };
      "plugins/imageframe.jar" = pkgs.fetchurl {
        url = "https://cdn.modrinth.com/data/lJFOpcEj/versions/mrtB9T1R/ImageFrame-2026.1.7.0.jar";
        sha512 = "64df8e91d359b9ade4dc2342d201a49afaf0c47a440eba6c4cab59172c768ca79d724d65c9357e10b45a55281f7b714585a9821e57c733c2f173d42c27809601";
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
      # "world/datapacks/guns-plus-plus.zip" = pkgs.fetchurl {
      #   url = "https://cdn.modrinth.com/data/kdch0Jxf/versions/I5EzZYoR/guns26-4v0-dp.zip";
      #   sha512 = "bc1b78995c75b548f618a68c3af6d75e27cebcb0a139e8d174b1b577d7487e46f0072fb98ed63fbd9d218cb2a6af85367896c3c57230768eb736a25d19679591";
      # };
    };

    # Configure Simple Voice Chat to advertise the server's live AirVPN IPv4 exit
    # (/run/airvpn/exit-ip4 written by airvpn-netns-up -> host 10.200.200.1:24454 via
    # airvpn netns DNAT) so the home IP is never exposed, dual-stack clients always
    # connect over IPv4, and pool rotations never hit stale DDNS caches.
    extraStartPre = ''
      mkdir -p plugins/voicechat
      cfg="plugins/voicechat/voicechat-server.properties"
      voice_ip=""
      if [ -r /run/airvpn/exit-ip4 ]; then
        voice_ip="$(tr -d '[:space:]' < /run/airvpn/exit-ip4 || true)"
      fi
      if [ -z "$voice_ip" ]; then
        voice_ip="$(${pkgs.getent}/bin/getent ahostsv4 udpvoice.airdns.org 2>/dev/null | sed -n '1s/[[:space:]].*//p' || true)"
      fi
      voice_host="''${voice_ip:+''${voice_ip}:16187}"
      voice_host="''${voice_host:-udpvoice.airdns.org:16187}"
      if [ ! -f "$cfg" ]; then
        cat > "$cfg" <<EOF
      port=24454
      bind_address=
      voice_host=$voice_host
      EOF
      else
        if grep -q '^port=' "$cfg"; then
          sed -i 's|^port=.*|port=24454|' "$cfg"
        else
          echo 'port=24454' >> "$cfg"
        fi
        if grep -q '^voice_host=' "$cfg"; then
          sed -i "s|^voice_host=.*|voice_host=$voice_host|" "$cfg"
        else
          echo "voice_host=$voice_host" >> "$cfg"
        fi
      fi
    '';
  };

  systemd.services.minecraft-server-paper264 = {
    after = [ "airvpn-netns.service" ];
    startLimitIntervalSec = lib.mkForce 0;
    serviceConfig = {
      Restart = lib.mkForce "always";
      RestartSec = "5s";
    };
  };
}
