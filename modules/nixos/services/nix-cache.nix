{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.custom.services.nixCache;
  serverCfg = cfg.server;
  clientCfg = cfg.client;
  builderServerCfg = cfg.builder.server;
  builderClientCfg = cfg.builder.client;

  # When this host is itself the cache server, query localhost so its own
  # downloads and remote-build dependency fetches also warm ncps.
  effectiveClientUrl =
    if serverCfg.enable then "http://127.0.0.1:${toString serverCfg.port}" else clientCfg.url;
in
{
  options.custom.services.nixCache = {
    server = {
      enable = lib.mkEnableOption "ncps pull-through Nix binary cache proxy server";

      port = lib.mkOption {
        type = lib.types.port;
        default = 8501;
        description = "TCP port for ncps to listen on.";
      };

      hostName = lib.mkOption {
        type = lib.types.str;
        default = "compute";
        description = "Hostname advertised by ncps.";
      };

      storagePath = lib.mkOption {
        type = lib.types.path;
        default = "/var/lib/ncps";
        description = "Local directory for ncps cached NARs and SQLite database.";
      };

      maxSize = lib.mkOption {
        type = lib.types.str;
        default = "50G";
        description = "Maximum local cache size enforced by LRU eviction.";
      };

      lruSchedule = lib.mkOption {
        type = lib.types.str;
        default = "0 2 * * *";
        description = "Cron schedule for ncps LRU cache eviction.";
      };

      upstreamUrls = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [
          "https://cache.nixos.org"
          "https://nyx-cache.chaotic.cx"
          "https://nix-community.cachix.org"
          "https://nix-gaming.cachix.org"
          "https://noctalia.cachix.org"
        ];
        description = "Upstream binary cache URLs proxied by ncps.";
      };

      upstreamPublicKeys = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [
          "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
          "nyx-cache.chaotic.cx:dJxTrgMC3V3cFfyIiBQDQorG6k1LsqurH/srpMSq7qk="
          "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
          "nix-gaming.cachix.org-1:nbjlureqMbRAxR1gJ/f3hxemL9svXaZF/Ees8vCUUs4="
          "lantian:EeAUQ+W+6r7EtwnmYjeVwx5kOGEBpjlBfPlzGlTNvHc="
          "noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4="
        ];
        description = "Public keys used by ncps to verify upstream store paths.";
      };

      openFirewall = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Open the ncps TCP port in the firewall.";
      };
    };

    client = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Use the LAN ncps binary cache proxy with automatic fallback to upstream caches.";
      };

      url = lib.mkOption {
        type = lib.types.str;
        default = "http://192.168.50.232:8501";
        description = "Base URL of the ncps binary cache proxy.";
      };

      priority = lib.mkOption {
        type = lib.types.int;
        default = 10;
        description = "Nix substituter priority (lower is queried first; cache.nixos.org is 40).";
      };

      connectTimeout = lib.mkOption {
        type = lib.types.int;
        default = 5;
        description = "Seconds before Nix gives up on an unreachable cache and falls back to upstream.";
      };
    };

    builder = {
      server = {
        enable = lib.mkEnableOption "accept distributed Nix remote builds over SSH";

        user = lib.mkOption {
          type = lib.types.str;
          default = "nix-builder";
          description = "Dedicated system user for incoming Nix remote builds.";
        };

        authorizedKeys = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [
            "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPCHsjBvdZ7/oqWa0YK1dD6NLSgr1d+eJk9YnrD3tAGj bossjaylen145@gmail.com"
          ];
          description = "SSH public keys authorized to submit remote Nix builds.";
        };
      };

      client = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = !builderServerCfg.enable;
          description = "Offload Nix builds to the remote builder with automatic local fallback when unreachable.";
        };

        sshAlias = lib.mkOption {
          type = lib.types.str;
          default = "nix-builder-compute";
          description = "SSH Host alias configured in /etc/ssh/ssh_config for the remote builder.";
        };

        hostName = lib.mkOption {
          type = lib.types.str;
          default = "192.168.50.232";
          description = "IP address or hostname of the remote Nix builder.";
        };

        sshUser = lib.mkOption {
          type = lib.types.str;
          default = "nix-builder";
          description = "SSH user on the remote Nix builder.";
        };

        publicHostKey = lib.mkOption {
          type = lib.types.str;
          default = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINUsZg4CEYxqgLPAx9lQ/b8FS9ylsXuuhK5aEy2FiHGH";
          description = "SSH host public key of the remote builder for /etc/ssh/ssh_known_hosts.";
        };

        sopsKey = lib.mkOption {
          type = lib.types.str;
          default = "github_ssh_key";
          description = "Key name in secrets/common.yaml containing the SSH private key for remote builds.";
        };

        maxJobs = lib.mkOption {
          type = lib.types.int;
          default = 16;
          description = "Maximum concurrent build jobs advertised by the remote builder.";
        };

        speedFactor = lib.mkOption {
          type = lib.types.int;
          default = 2;
          description = "Relative build speed factor (>1 prefers remote builder over localhost while keeping local fallback).";
        };

        connectTimeout = lib.mkOption {
          type = lib.types.int;
          default = 5;
          description = "SSH ConnectTimeout in seconds so offline/off-LAN builds fail over to localhost quickly.";
        };

        supportedFeatures = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [
            "nixos-test"
            "benchmark"
            "big-parallel"
            "kvm"
          ];
          description = "Nix system features supported by the remote builder.";
        };
      };
    };
  };

  config = lib.mkMerge [
    (lib.mkIf serverCfg.enable {
      services.ncps = {
        enable = true;
        analytics.reporting.enable = false;
        prometheus.enable = true;

        server.addr = ":${toString serverCfg.port}";

        cache = {
          hostName = serverCfg.hostName;
          # Pass upstream signatures straight through so clients don't need an extra cache key.
          signNarinfo = false;
          storage.local = serverCfg.storagePath;
          maxSize = serverCfg.maxSize;
          lru.schedule = serverCfg.lruSchedule;
          upstream = {
            urls = serverCfg.upstreamUrls;
            publicKeys = serverCfg.upstreamPublicKeys;
            dialerTimeout = "5s";
            responseHeaderTimeout = "10s";
          };
        };
      };

      networking.firewall.allowedTCPPorts = lib.mkIf serverCfg.openFirewall [
        serverCfg.port
      ];
    })

    (lib.mkIf clientCfg.enable {
      nix.settings = {
        substituters = lib.mkBefore [
          "${effectiveClientUrl}?priority=${toString clientCfg.priority}"
        ];
        connect-timeout = lib.mkDefault clientCfg.connectTimeout;
        fallback = lib.mkDefault true;
      };
    })

    (lib.mkIf builderServerCfg.enable {
      users.groups.${builderServerCfg.user} = { };

      users.users.${builderServerCfg.user} = {
        isSystemUser = true;
        group = builderServerCfg.user;
        shell = pkgs.bash;
        openssh.authorizedKeys.keys = builderServerCfg.authorizedKeys;
      };

      nix.settings = {
        allowed-users = [ builderServerCfg.user ];
        trusted-users = [
          "root"
          builderServerCfg.user
        ];
      };
    })

    (lib.mkIf builderClientCfg.enable {
      sops.secrets."nix_builder_ssh_key" = {
        key = builderClientCfg.sopsKey;
        sopsFile = ../../../secrets/common.yaml;
        owner = "root";
        group = "root";
        mode = "0400";
      };

      programs.ssh = {
        knownHosts.${builderClientCfg.sshAlias} = {
          hostNames = [
            builderClientCfg.hostName
            builderClientCfg.sshAlias
          ];
          publicKey = builderClientCfg.publicHostKey;
        };

        extraConfig = ''
          Host ${builderClientCfg.sshAlias}
            HostName ${builderClientCfg.hostName}
            User ${builderClientCfg.sshUser}
            IdentityFile ${config.sops.secrets."nix_builder_ssh_key".path}
            IdentitiesOnly yes
            ConnectTimeout ${toString builderClientCfg.connectTimeout}
            ServerAliveInterval 15
            ServerAliveCountMax 3
        '';
      };

      nix = {
        distributedBuilds = true;
        settings.builders-use-substitutes = true;
        buildMachines = [
          {
            hostName = builderClientCfg.sshAlias;
            protocol = "ssh-ng";
            sshUser = builderClientCfg.sshUser;
            sshKey = config.sops.secrets."nix_builder_ssh_key".path;
            system = "x86_64-linux";
            inherit (builderClientCfg)
              maxJobs
              speedFactor
              supportedFeatures
              ;
          }
        ];
      };
    })
  ];
}
