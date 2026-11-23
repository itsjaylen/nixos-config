{ config, ... }:
let
  infraSecrets = ../../../../secrets/server/infra.yaml;
  domain = "netbird.itsjaylen.com";
in
{
  sops.secrets = {
    "netbird_auth_secret".sopsFile = infraSecrets;
    "netbird_store_encryption_key".sopsFile = infraSecrets;
    "netbird_session_cookie_key".sopsFile = infraSecrets;
  };

  sops.templates."netbird-server-config.yaml" = {
    owner = "root";
    mode = "0400";
    content = ''
      server:
        listenAddress: ":80"
        exposedAddress: "https://${domain}:443"
        stunPorts:
          - 3478
        metricsPort: 9095
        healthcheckAddress: ":9000"
        logLevel: "info"
        logFile: "console"
        authSecret: "${config.sops.placeholder.netbird_auth_secret}"
        dataDir: "/var/lib/netbird"
        auth:
          issuer: "https://${domain}/oauth2"
          signKeyRefreshEnabled: true
          sessionCookieEncryptionKey: "${config.sops.placeholder.netbird_session_cookie_key}"
          dashboardRedirectURIs:
            - "https://${domain}/nb-auth"
            - "https://${domain}/nb-silent-auth"
          cliRedirectURIs:
            - "http://localhost:53000/"
        reverseProxy:
          trustedHTTPProxies:
            - "127.0.0.1/32"
            - "192.168.50.188/32"
            - "10.42.0.0/16"
        store:
          engine: "sqlite"
          encryptionKey: "${config.sops.placeholder.netbird_store_encryption_key}"
    '';
  };

  systemd.tmpfiles.rules = [
    "d /var/lib/netbird-server 0750 root root -"
  ];

  virtualisation.oci-containers = {
    backend = "podman";

    containers = {
      netbird-server = {
        image = "docker.io/netbirdio/netbird-server:latest";
        cmd = [
          "--config"
          "/etc/netbird/config.yaml"
        ];
        ports = [
          "8082:80"
          "3478:3478/udp"
        ];
        volumes = [
          "/var/lib/netbird-server:/var/lib/netbird"
          "${config.sops.templates."netbird-server-config.yaml".path}:/etc/netbird/config.yaml:ro"
        ];
      };

      netbird-dashboard = {
        image = "docker.io/netbirdio/dashboard:latest";
        ports = [
          "8083:80"
        ];
        environment = {
          NETBIRD_MGMT_API_ENDPOINT = "https://${domain}";
          NETBIRD_MGMT_GRPC_API_ENDPOINT = "https://${domain}";
          AUTH_AUTHORITY = "https://${domain}/oauth2";
          AUTH_CLIENT_ID = "netbird-dashboard";
          AUTH_AUDIENCE = "netbird-dashboard";
          AUTH_CLIENT_SECRET = "";
          USE_AUTH0 = "false";
          AUTH_SUPPORTED_SCOPES = "openid profile email groups";
          AUTH_REDIRECT_URI = "/nb-auth";
          AUTH_SILENT_REDIRECT_URI = "/nb-silent-auth";
        };
      };
    };
  };

  systemd.services.podman-netbird-server.restartTriggers = [
    config.sops.templates."netbird-server-config.yaml".path
  ];

  networking.firewall = {
    allowedTCPPorts = [
      8082 # netbird-server HTTP/gRPC/Relay (proxied by K3s Traefik)
      8083 # netbird-dashboard UI (proxied by K3s Traefik)
    ];
    allowedUDPPorts = [
      3478 # NetBird built-in STUN server
    ];
  };
}
