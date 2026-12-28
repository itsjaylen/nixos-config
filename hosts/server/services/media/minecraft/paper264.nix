{ lib, pkgs, ... }:

let
  # Built from PlayPro/CoreProtect master (which includes Bukkit_v26_4) with
  # LATEST_VERSION bumped from 26.4 -> 26.4.1 until CoreProtect CE 25.1 drops.
  coreprotect = (pkgs.maven.override { jdk_headless = pkgs.jdk25_headless; }).buildMavenPackage {
    pname = "coreprotect";
    version = "25.0-unstable-2026-12-22";

    src = pkgs.fetchFromGitHub {
      owner = "PlayPro";
      repo = "CoreProtect";
      rev = "060d4dae98577a03ca1fbe612376902d6dee4938";
      hash = "sha256-pdbiqvmyw5taKDdXdoGnXUwPz+3W2n8OSf/5xTD1Wo4=";
    };

    mvnHash = "sha256-Q2rTJg1GXyvtNh/6YYvNE3zBEHtqyEI7BKn4XGB3gbY=";
    mvnParameters = "-Dproject.branch=development -DskipTests=true -Dmaven.test.skip=true";
    doCheck = false;

    postPatch = ''
      substituteInPlace src/main/java/net/coreprotect/config/ConfigHandler.java \
        --replace-fail 'LATEST_VERSION = "26.4";' 'LATEST_VERSION = "26.4.1";'
    '';

    installPhase = ''
      runHook preInstall
      install -Dm644 target/CoreProtect-*.jar "$out/share/coreprotect.jar"
      runHook postInstall
    '';
  };

  # Repack EssentialsX so every command/alias is strictly e-prefixed (/efly, /etp, /ebal, ...).
  # Leaving vanilla commands (/tp, /kill, /return, /clear, etc.) unclaimed prevents EssentialsX
  # from hijacking datapack .mcfunction calls on Paper.
  essentialsx = let
    upstream = pkgs.fetchurl {
      url = "https://cdn.modrinth.com/data/hXiIvTyT/versions/B0EYVC8h/EssentialsX-2.22.1.jar";
      sha512 = "fcba6507224594fe50113675878ec0fcbf22eb9bc9d2aac4187fab29c87fae67774df34a6963152a83fc166e48927ea3fce117a7980992b355d31a0ef636d829";
    };
  in pkgs.runCommand "essentialsx-eprefix-2.22.1" {
    nativeBuildInputs = [ pkgs.jdk25_headless pkgs.python3 ];
  } ''
    mkdir -p src/com/earth2me/essentials/commands classes res

    python3 - ${upstream} <<'PY'
    import os, re, sys, zipfile

    orig_jar = sys.argv[1]
    with zipfile.ZipFile(orig_jar) as z:
        yml = z.read("plugin.yml").decode("utf-8")
        msg_files = [n for n in z.namelist() if re.match(r"^messages.*\.properties$", n)]

        out_lines = []
        in_cmds = False
        cur = None
        cmds = []
        seen_names = set()

        for line in yml.splitlines(keepends=True):
            if line.startswith("commands:"):
                in_cmds = True
                out_lines.append(line)
                continue
            if in_cmds and line.strip() and not line.startswith(" "):
                in_cmds = False
                cur = None
                out_lines.append(line)
                continue
            if in_cmds:
                m = re.match(r"^  ([a-zA-Z0-9_-]+):\s*$", line)
                if m:
                    cur = m.group(1)
                    cmds.append(cur)
                    new_primary = "e" + cur
                    seen_names.add(new_primary)
                    out_lines.append(f"  {new_primary}:\n")
                    continue
                m2 = re.match(r"^    aliases:\s*\[([^\]]*)\]\s*$", line)
                if m2 and cur:
                    als = [a.strip() for a in m2.group(1).split(",") if a.strip()]
                    new_als = []
                    for a in als:
                        if not a.startswith("e"):
                            continue
                        if (a[1:] not in als) and (a != "e" + cur) and (("e" + a) in als):
                            continue
                        if a in seen_names:
                            continue
                        seen_names.add(a)
                        new_als.append(a)
                    if new_als:
                        out_lines.append(f"    aliases: [{', '.join(new_als)}]\n")
                    continue
            out_lines.append(line)

        with open("res/plugin.yml", "w", encoding="utf-8") as f:
            f.writelines(out_lines)

        cmd_set = set(cmds)
        for mf in msg_files:
            raw = z.read(mf).decode("utf-8")
            existing = {
                l.split("=", 1)[0]
                for l in raw.splitlines()
                if "=" in l and not l.lstrip().startswith("#")
            }
            extra = []
            for l in raw.splitlines():
                m = re.match(r"^([a-zA-Z0-9_-]+)(Command[A-Za-z0-9_]*)=(.*)$", l)
                if m and m.group(1) in cmd_set:
                    new_key = "e" + m.group(1) + m.group(2)
                    if new_key not in existing:
                        extra.append(f"{new_key}={m.group(3)}")
                        existing.add(new_key)
            if extra:
                with open(os.path.join("res", mf), "w", encoding="utf-8") as f:
                    f.write(raw)
                    if not raw.endswith("\n"):
                        f.write("\n")
                    f.write("\n".join(extra) + "\n")

    for c in cmds:
        with open(f"src/com/earth2me/essentials/commands/Commande{c}.java", "w", encoding="utf-8") as f:
            f.write(f"package com.earth2me.essentials.commands;\npublic class Commande{c} extends Command{c} {{}}\n")
    PY

    javac --release 21 -cp ${upstream} -d classes src/com/earth2me/essentials/commands/Commande*.java
    install -Dm644 ${upstream} "$out/share/essentialsx.jar"
    chmod u+w "$out/share/essentialsx.jar"
    jar uf "$out/share/essentialsx.jar" -C res . -C classes com
  '';
in
{
  services.minecraft-servers.servers.paper264 = {
    enable = true;
    package = pkgs.paperServers.paper-26_4.overrideAttrs {
      version = "26.4.1-build.93";
      src = pkgs.fetchurl {
        url = "https://fill-data.papermc.io/v1/objects/ba670a4a7c901911a4c54a5ac234c20428db3ea5c50bacb11ca2c5d614f12d5f/paper-26.4.1-93.jar";
        sha256 = "ba670a4a7c901911a4c54a5ac234c20428db3ea5c50bacb11ca2c5d614f12d5f";
      };
    };
    # Generational ZGC + Compact Object Headers (JDK 25) for sub-ms GC pauses at render-distance 25.
    jvmOpts = lib.concatStringsSep " " [
      "-Xms8G"
      "-Xmx8G"
      "-XX:+UseZGC"
      "-XX:+AlwaysPreTouch"
      "-XX:+DisableExplicitGC"
      "-XX:+PerfDisableSharedMem"
      "-XX:+UseStringDeduplication"
      "-XX:+UseCompactObjectHeaders"
    ];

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
        url = "https://cdn.modrinth.com/data/P1OZGk5p/versions/1pHnnvih/ViaVersion-5.13.3-SNAPSHOT.jar";
        sha512 = "a1f8adf96c9a162c86cd3af9ddf116e176500f824bfa6985fe3b9114f2eff8749666c42df925d6d5865000a6e4007ea8cfcb65972988d3da279925edb163e042";
      };
      "plugins/viabackwards.jar" = pkgs.fetchurl {
        url = "https://cdn.modrinth.com/data/NpvuJQoq/versions/NKCcX2ah/ViaBackwards-5.13.3-SNAPSHOT.jar";
        sha512 = "82409f4559d1288d0a2d8230c059404da3ce885e231fdad72df96e249844ae4a4f6e24d9c5bac24cd7b9ca5fb9e81d53f3e8afb446f6b7de803c31668da5e377";
      };
      "plugins/all-in-one-veinminer.jar" = pkgs.fetchurl {
        url = "https://cdn.modrinth.com/data/nUay74Bn/versions/NbJBoTI7/all-in-one-veinminer-treefeller-1.1.8.1.jar";
        sha512 = "004fe8b0c4a4affc945cb8def30d1329fd6dd0add18d136b34419989cffc18cfb2a2ae6fa45ead093488d71a37c44b6581308d6c107aa77bf67d4c9124874b29";
      };
      "plugins/auraskills.jar" = pkgs.fetchurl {
        url = "https://cdn.modrinth.com/data/uDdZAVls/versions/SBBKhB53/AuraSkills-2.4.2.jar";
        sha512 = "378671a5529b8a294aa000291b5004e3e31af6da4738b6fb0f377e1cf1d13f687082758afc8ea66595a406b43f907aa0073027c671a3e6ca510d00961dec2e41";
      };
      "plugins/auramobs.jar" = pkgs.fetchurl {
        url = "https://cdn.modrinth.com/data/6UcrL9wC/versions/2BURkljr/AuraMobs-2.3.0.jar";
        sha512 = "873e8f64a5023875b95f982dced37c5c0b4ab7d4f82142ff58a0aa6c12fb4e32601f043c06af6ffb6ed0ae52c6ab556491046aa35b16ec5923cffadc906ec3ba";
      };
      "plugins/lib-5555ff.jar" = pkgs.fetchurl {
        url = "https://cdn.modrinth.com/data/Lr1LVAwO/versions/tncU28we/lib-5555ff-v1.4.2-paper.jar";
        sha512 = "69b0c8c6219f00a0f481f94e5310b1fb58da2baf0a80237bdadfd819e36bb4e9665583799db79dc11c8ae65774a0bd0d2b4ee89e960ec2ab98860811a266d9a2";
      };
      "plugins/mob-heads.jar" = pkgs.fetchurl {
        url = "https://cdn.modrinth.com/data/82uI0waE/versions/eNSkmzYg/mob-heads-v5.6.1-paper.jar";
        sha512 = "b15bfe7616f4bfd7112405753376aa91477ad757a8e948b43e944a5559654c450e00a5f7fccfe0a6574677b2e591215d325c66e8f662b5cfcf49855b5105b545";
      };
      "plugins/voicechat.jar" = pkgs.fetchurl {
        url = "https://cdn.modrinth.com/data/9eGKb6K1/versions/D1HSyonS/voicechat-bukkit-2.6.28.jar";
        sha512 = "bda63475d160b985beff48593efe4cb24d156109785a58abd91983e850f237e0283ffb9c122be73cef770787ee50065b06442b15381c3d83c9d2e1a2aa6d86e4";
      };
      "plugins/cdisc.jar" = pkgs.fetchurl {
        url = "https://cdn.modrinth.com/data/uQjcky5I/versions/3bD0fSLE/cdisc-2.2.7-upd1.jar";
        sha512 = "2bc31197b1b2a71aa075509536870537240ff4e493e2e66ef81a2dcbf3e079c4ec370a80c77d91406bd6c760f19a504cc8a3697331b19c0bb8ab21e47cb93d73";
      };
      "plugins/silktouchspawnerz.jar" = pkgs.fetchurl {
        url = "https://cdn.modrinth.com/data/sIH0YA3R/versions/308Z9BrF/SilkTouchSpawnerZ-1.2.jar";
        sha512 = "50c20a093c0b137eff5689a6fc73a5f2c13330dfed0c712b2dbdde46e4d980632a72961e6e1be33497579b30a2d2792b863118985472b5d583d27ec23caeb84b";
      };
      "plugins/sleep.jar" = pkgs.fetchurl {
        url = "https://cdn.modrinth.com/data/WTzuSu8P/versions/ydLlaysc/sleep-v4.5.2-paper.jar";
        sha512 = "710602ed935f7c08fa7937aac0773f36808e68fe508fd14fb5b8d781d41dd43eb41cacd90465d8010bda5eceb52126d295c113aa64a361dee28c71858a48a598";
      };
      "plugins/imageframe.jar" = pkgs.fetchurl {
        url = "https://cdn.modrinth.com/data/lJFOpcEj/versions/mrtB9T1R/ImageFrame-2026.1.7.0.jar";
        sha512 = "64df8e91d359b9ade4dc2342d201a49afaf0c47a440eba6c4cab59172c768ca79d724d65c9357e10b45a55281f7b714585a9821e57c733c2f173d42c27809601";
      };
      "plugins/dreamdisplays.jar" = pkgs.fetchurl {
        url = "https://cdn.modrinth.com/data/4IIKQyBu/versions/ZURdcoVX/dreamdisplays-paper-1.10.13.jar";
        sha512 = "9f24c9135f52240c35f0332fab841a1c44efe25184bec6fc6fee398a0df0e1da95ff397fd5a514e4de61826f44c81271b4f2d44c905b6946bbc35d4992b7a493";
      };
      "plugins/luckperms.jar" = pkgs.fetchurl {
        url = "https://cdn.modrinth.com/data/Vebnzrzj/versions/kDV5uNjT/LuckPerms-Bukkit-5.5.95.jar";
        sha512 = "4d9fab157dafa710fb3277b2b5ade1d01590e14cef17e0210acc36360aa3d5a0987d5878424c8c4f643ea1922870c63e2026180092a49cf33d6eaa0db111648f";
      };
      "plugins/multiverse-core.jar" = pkgs.fetchurl {
        url = "https://cdn.modrinth.com/data/3wmN97b8/versions/2KFzaPNh/multiverse-core-5.9.0.jar";
        sha512 = "ffac44429f64e68a5dea9b0463e2ac70daedbe0e13bb2f7285355a94c30cfbb67c0076a6a9c5cbdeda647523b4f140f0f61d051f1ddfc71ffbb665c384fa4760";
      };
      "plugins/worldedit.jar" = pkgs.fetchurl {
        url = "https://cdn.modrinth.com/data/1u6JkXh5/versions/zKJ4fmA9/worldedit-bukkit-7.4.7-beta-01.jar";
        sha512 = "396ec07991e948eac2f49408640a7bc58a77e54ba2edd5321995623398b155f7ff7db8f012a576e720a3de384d2f97f7d83a940f4d40ae7251012735de6647e1";
      };
      "plugins/fancynpcs.jar" = pkgs.fetchurl {
        name = "FancyNpcs-2.13.0+393.jar";
        url = "https://cdn.modrinth.com/data/EeyAn23L/versions/pcOQFoQo/FancyNpcs-2.13.0%2B393.jar";
        sha512 = "479f6458edc5b5ebc55c663ed918987e1bc8896b840cd6b01788d816dad399bf00805eae9c8d833be15e719922d0d209e1626b570bc30832bd5090cea6724baf";
      };
      "plugins/fancyholograms.jar" = pkgs.fetchurl {
        name = "FancyHolograms-2.13.0+203.jar";
        url = "https://cdn.modrinth.com/data/5QNgOj66/versions/LEOPP23A/FancyHolograms-2.13.0%2B203.jar";
        sha512 = "a6864a56c3147766c301ddf0a97bbaeb1251ef27c50feaf16aded8b90e99bb7fa9e36f69599d67035d2e863aedc91d131d226b0f36c6cad2dbfa63f8c16bc61a";
      };
      "plugins/gsit.jar" = pkgs.fetchurl {
        url = "https://cdn.modrinth.com/data/GOHbQGyX/versions/qANr4L2u/GSit-3.9.0.jar";
        sha512 = "482d2efdd861cb61e3917c5a0a7c8d05b710177c2d3a95003f4ecdd625db44e08437cf6b92e008457ad6f1e4cefe21565cdf251a82152db89973ad58198f4ee7";
      };
      "plugins/thebrewingproject.jar" = pkgs.fetchurl {
        url = "https://cdn.modrinth.com/data/4zxCmDBL/versions/IGaCSyVF/TheBrewingProject-3.6.1-beta.jar";
        sha512 = "7232ce6c0fcccd44000cbc73afe2892dd5bc13550672fc8756f114289cc5e240c18d2c8748b12517ba0b4a463c53416dda9cfe1c2038a071edcda2cf14652c9b";
      };
      "plugins/placeholderapi.jar" = pkgs.fetchurl {
        url = "https://cdn.modrinth.com/data/lKEzGugV/versions/pIvQcXW8/PlaceholderAPI-2.12.3.jar";
        sha512 = "f048d55b633fd816c08e2e4472bd54a75fc4d13534682e6e7745408253d2f393706efdc389d12ca2cf28d4dc035a9afdda3eed9ecde51c7e332831391d9b6479";
      };
      "plugins/vaultunlocked.jar" = pkgs.fetchurl {
        url = "https://cdn.modrinth.com/data/ayRaM8J7/versions/PekMzpZA/VaultUnlocked-2.21.1.jar";
        sha512 = "0ae5ffb3dd6e5adfb0e98791d8c28a2e2e3f9a380ac775f0affa8aade681c08ec34be5f9a150ba43cea343b2d40faf9402830769b0b85817fdeda883bf76f62e";
      };
      "plugins/essentialsx.jar" = "${essentialsx}/share/essentialsx.jar";
      "plugins/casinocore.jar" = pkgs.fetchurl {
        url = "https://cdn.modrinth.com/data/CfHZm2as/versions/Aiby8Bol/CasinoCore-5.0.jar";
        sha512 = "b0e1af429abdd9b5136865a17178faf53e505e67ccaefb1217d89b4f8f289224cbbca31db309ba9bc8cdde0c978c2fd380b37f61a3e46e128459c577a06d88c1";
      };
      "plugins/coreprotect.jar" = "${coreprotect}/share/coreprotect.jar";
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
      "world/datapacks/gardeners-dream.zip" = pkgs.fetchurl {
        url = "https://cdn.modrinth.com/data/cPfmk5E3/versions/8UZLtnlR/gardeners-dream-v2.6.1-26.3-26.4.zip";
        sha512 = "ab41b35328c43cb5edf103ca6a955184f23432c16dc8e5af2cba1c396182f856b233115636c24e776c541e42c29e8d39d29cf8eeebca9d5e220980ff8262d3b2";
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

      # Hide AuraMobs mob level/health nametag UI
      auramobs_cfg="plugins/AuraMobs/config.yml"
      if [ -f "$auramobs_cfg" ]; then
        sed -i '/^custom_name:/,/^[^ ]/ s/^  enabled: true$/  enabled: false/' "$auramobs_cfg"
      fi
    '';
  };

  systemd.services.minecraft-server-paper264 = {
    after = [ "airvpn-netns.service" ];
    wants = [ "airvpn-netns.service" ];
    partOf = [ "airvpn-netns.service" ];
    startLimitIntervalSec = lib.mkForce 0;
    serviceConfig = {
      Restart = lib.mkForce "always";
      RestartSec = "5s";
    };
  };
}
