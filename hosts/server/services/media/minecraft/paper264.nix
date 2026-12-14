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
