{
  config,
  host,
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

  # Resolve each cache tier URL: when a tier runs on this host, talk to
  # 127.0.0.1 so local downloads and remote-build fetches warm the local ncps.
  resolvedCacheSubstituters = map (
    tier:
    let
      targetHost = if tier.name == host && serverCfg.enable then "127.0.0.1" else tier.hostName;
    in
    "http://${targetHost}:${toString tier.port}?priority=${toString tier.priority}"
  ) clientCfg.caches;

  # Never register this host as its own remote builder.
  effectiveBuildMachines = lib.filter (m: m.name != host) builderClientCfg.machines;
  enableBuilderClient = builderClientCfg.enable && effectiveBuildMachines != [ ];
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
        default = host;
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

      extraUpstreamUrls = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = "Higher-priority upstream cache URLs prepended before the internet upstreams (e.g. chaining compute's ncps through server's ncps so both stay warm).";
      };

      upstreamUrls = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [
          "https://cache.nixos.org"
          "https://nyx-cache.chaotic.cx"
          "https://nix-community.cachix.org"
          "https://nix-gaming.cachix.org"
          "https://noctalia.cachix.org"
          "https://rex-rune.cachix.org"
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
          "rex-rune.cachix.org-1:a4YAUumUdnqntmKL5x1x7tg5v6JQ7Th2S8oBIZlO71E="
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
        description = "Use the LAN ncps binary cache tier(s) with automatic fallback to upstream caches.";
      };

      caches = lib.mkOption {
        type = lib.types.listOf (
          lib.types.submodule {
            options = {
              name = lib.mkOption {
                type = lib.types.str;
                description = "Host name matching `host` specialArg (used to rewrite local tier to 127.0.0.1).";
              };
              hostName = lib.mkOption {
                type = lib.types.str;
                description = "LAN IP or hostname of this ncps server.";
              };
              port = lib.mkOption {
                type = lib.types.port;
                default = 8501;
                description = "TCP port of this ncps server.";
              };
              priority = lib.mkOption {
                type = lib.types.int;
                description = "Nix substituter priority (lower is queried first; cache.nixos.org is 40).";
              };
            };
          }
        );
        default = [
          {
            name = "compute";
            hostName = "192.168.50.232";
            port = 8501;
            priority = 10;
          }
          {
            name = "server";
            hostName = "192.168.50.188";
            port = 8501;
            priority = 20;
          }
        ];
        description = "Ordered LAN ncps binary cache tiers (compute -> server -> upstream).";
      };

      connectTimeout = lib.mkOption {
        type = lib.types.int;
        default = 5;
        description = "Seconds before Nix gives up on an unreachable cache tier and falls back to the next one.";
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
          default = true;
          description = "Offload Nix builds to LAN builders (compute -> server -> localhost) with automatic fallback.";
        };

        sopsKey = lib.mkOption {
          type = lib.types.str;
          default = "github_ssh_key";
          description = "Key name in secrets/common.yaml containing the SSH private key for remote builds.";
        };

        connectTimeout = lib.mkOption {
          type = lib.types.int;
          default = 5;
          description = "SSH ConnectTimeout in seconds so offline/off-LAN builds fail over quickly.";
        };

        machines = lib.mkOption {
          type = lib.types.listOf (
            lib.types.submodule {
              options = {
                name = lib.mkOption {
                  type = lib.types.str;
                  description = "Host name matching `host` specialArg (automatically filtered out on self).";
                };
                sshAlias = lib.mkOption {
                  type = lib.types.str;
                  description = "SSH Host alias configured in /etc/ssh/ssh_config.";
                };
                hostName = lib.mkOption {
                  type = lib.types.str;
                  description = "IP address or hostname of the remote builder.";
                };
                sshUser = lib.mkOption {
                  type = lib.types.str;
                  default = "nix-builder";
                  description = "SSH user on the remote builder.";
                };
                publicHostKey = lib.mkOption {
                  type = lib.types.str;
                  description = "SSH host public key for /etc/ssh/ssh_known_hosts.";
                };
                maxJobs = lib.mkOption {
                  type = lib.types.int;
                  description = "Maximum concurrent build jobs advertised by this builder.";
                };
                speedFactor = lib.mkOption {
                  type = lib.types.int;
                  description = "Relative build speed factor (higher is preferred first; localhost is 1).";
                };
                supportedFeatures = lib.mkOption {
                  type = lib.types.listOf lib.types.str;
                  default = [
                    "nixos-test"
                    "benchmark"
                    "big-parallel"
                    "kvm"
                  ];
                  description = "Nix system features supported by this builder.";
                };
              };
            }
          );
          default = [
            {
              name = "compute";
              sshAlias = "nix-builder-compute";
              hostName = "192.168.50.232";
              maxJobs = 16;
              speedFactor = 4;
              publicHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINUsZg4CEYxqgLPAx9lQ/b8FS9ylsXuuhK5aEy2FiHGH";
            }
            {
              name = "server";
              sshAlias = "nix-builder-server";
              hostName = "192.168.50.188";
              maxJobs = 12;
              speedFactor = 2;
              publicHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIE/0NnftI6sYxO1mAeJrTlAnj3bqqgFtXoWiqGP2lokb";
            }
          ];
          description = "Ordered LAN remote builders (compute -> server -> localhost).";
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
            urls = serverCfg.extraUpstreamUrls ++ serverCfg.upstreamUrls;
            publicKeys = serverCfg.upstreamPublicKeys;
            dialerTimeout = "5s";
          };
        };
      };

      networking.firewall.allowedTCPPorts = lib.mkIf serverCfg.openFirewall [
        serverCfg.port
      ];
    })

    (lib.mkIf clientCfg.enable {
      nix.settings = {
        substituters = lib.mkBefore resolvedCacheSubstituters;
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
        trusted-users = [ builderServerCfg.user ];
      };
    })

    (lib.mkIf enableBuilderClient {
      sops.secrets."nix_builder_ssh_key" = {
        key = builderClientCfg.sopsKey;
        sopsFile = ../../../secrets/common.yaml;
        owner = "root";
        group = "root";
        mode = "0400";
      };

      programs.ssh = {
        knownHosts = builtins.listToAttrs (
          map (m: {
            name = m.sshAlias;
            value = {
              hostNames = [
                m.hostName
                m.sshAlias
              ];
              publicKey = m.publicHostKey;
            };
          }) effectiveBuildMachines
        );

        extraConfig = lib.concatMapStringsSep "\n" (m: ''
          Host ${m.sshAlias}
            HostName ${m.hostName}
            User ${m.sshUser}
            IdentityFile ${config.sops.secrets."nix_builder_ssh_key".path}
            IdentitiesOnly yes
            ConnectTimeout ${toString builderClientCfg.connectTimeout}
            ServerAliveInterval 15
            ServerAliveCountMax 3
        '') effectiveBuildMachines;
      };

      nix = {
        distributedBuilds = true;
        settings.builders-use-substitutes = true;
        buildMachines = map (m: {
          hostName = m.sshAlias;
          protocol = "ssh-ng";
          sshUser = m.sshUser;
          sshKey = config.sops.secrets."nix_builder_ssh_key".path;
          system = "x86_64-linux";
          inherit (m)
            maxJobs
            speedFactor
            supportedFeatures
            ;
        }) effectiveBuildMachines;
      };
    })
  ];
}
