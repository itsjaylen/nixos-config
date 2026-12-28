_: {
  services.adguardhome = {
    enable = true;
    settings = {
      http.address = "0.0.0.0:3005";
      dns = {
        bind_hosts = [
          "127.0.0.1"
          "192.168.50.188"
        ];
        port = 53;
        # Disable per-client rate limiting (default 20 req/s drops local service bursts, causing 5s/10s DNS timeouts)
        ratelimit = 0;
        # Query all upstreams in parallel and refresh hot cache entries in the background
        upstream_mode = "parallel";
        cache_optimistic = true;
        upstream_dns = [
          "9.9.9.9"
          "149.112.112.112"
          "1.1.1.1"
        ];
        bootstrap_dns = [
          "9.9.9.9"
          "1.1.1.1"
        ];
      };
      dhcp = {
        enabled = false;
      };
      filtering = {
        filters = [
          {
            enabled = true;
            url = "https://adguardteam.github.io/HostlistsRegistry/assets/filter_1.txt";
            name = "AdGuard DNS filter";
          }
          {
            enabled = true;
            url = "https://raw.githubusercontent.com/uBlockOrigin/uAssets/master/filters/filters.txt";
            name = "uBlock Origin – Filters";
          }
          {
            enabled = true;
            url = "https://raw.githubusercontent.com/uBlockOrigin/uAssets/master/filters/badware.txt";
            name = "uBlock Origin – Badware risks";
          }
          {
            enabled = true;
            url = "https://raw.githubusercontent.com/uBlockOrigin/uAssets/master/filters/privacy.txt";
            name = "uBlock Origin – Privacy";
          }
          {
            enabled = true;
            url = "https://raw.githubusercontent.com/uBlockOrigin/uAssets/master/filters/annoyances.txt";
            name = "uBlock Origin – Annoyances";
          }
          {
            enabled = true;
            url = "https://raw.githubusercontent.com/yokoffing/filterlists/main/privacy_essentials.txt";
            name = "Yokoffing Privacy Essentials";
          }
          {
            enabled = true;
            url = "https://raw.githubusercontent.com/yokoffing/filterlists/main/annoyance_list.txt";
            name = "Yokoffing Annoyances";
          }
          {
            enabled = true;
            url = "https://raw.githubusercontent.com/yokoffing/filterlists/main/youtube_clear_view.txt";
            name = "Yokoffing YouTube Clear View";
          }
          {
            enabled = true;
            url = "https://raw.githubusercontent.com/yokoffing/filterlists/main/click2load.txt";
            name = "Yokoffing Click2Load";
          }
          {
            enabled = true;
            url = "https://raw.githubusercontent.com/yokoffing/filterlists/main/clean_reading_experience.txt";
            name = "Yokoffing Clean Reading Experience";
          }
          {
            enabled = true;
            url = "https://v.firebog.net/hosts/AdguardDNS.txt";
            name = "Firebog Trusted";
          }
          {
            enabled = true;
            url = "https://raw.githubusercontent.com/r0xd4n3t/pihole-adblock-lists/main/pihole_adlists.txt";
            name = "Pi-hole Adblock Lists";
          }
        ];
      };
      user_rules = [
        "||home.arpa^$dnsrewrite=192.168.50.188"
        "||git.arpa^$dnsrewrite=192.168.50.188"
        "||files.arpa^$dnsrewrite=192.168.50.188"
        "||adguard.arpa^$dnsrewrite=192.168.50.188"
        "||grafana.arpa^$dnsrewrite=192.168.50.188"
        "||prometheus.arpa^$dnsrewrite=192.168.50.188"
        "||immich.arpa^$dnsrewrite=192.168.50.188"
        "||obs.arpa^$dnsrewrite=192.168.50.188"
        "||ingest.arpa^$dnsrewrite=192.168.50.188"
        "||rustlog.arpa^$dnsrewrite=192.168.50.188"
        "||twitch.arpa^$dnsrewrite=192.168.50.188"
        "||aglaea.arpa^$dnsrewrite=192.168.50.188"
        "||s3.arpa^$dnsrewrite=192.168.50.188"
        "||backrest.arpa^$dnsrewrite=192.168.50.188"
        "||mc.arpa^$dnsrewrite=192.168.50.188"
        "||aio.arpa^$dnsrewrite=192.168.50.188"
        "||streams.arpa^$dnsrewrite=192.168.50.188"
        "||qbit.arpa^$dnsrewrite=192.168.50.188"
        "||netbird.itsjaylen.com^$dnsrewrite=192.168.50.188"
        # Allowlist TCPShield CNAME targets used by play.itsjaylen.com (Minecraft)
        "@@||tcpshield.net^"
        "@@||tcpshield.com^"
        # Allowlist AWS IP check used by AIOStreams' built-in proxy (blocking it resolves to 0.0.0.0 -> local Traefik self-signed TLS)
        "@@||checkip.amazonaws.com^"
        "||ads.example.com^"
        "||trackers.example.org^"
      ];
    };
  };

  networking.firewall.allowedTCPPorts = [
    3005
    53
  ];
  networking.firewall.allowedUDPPorts = [ 53 ];
}
