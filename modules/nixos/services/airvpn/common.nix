{ lib, pkgs }:
let
  lanCidrsV4 = [
    "10.0.0.0/8"
    "172.16.0.0/12"
    "192.168.0.0/16"
    "100.64.0.0/10" # CGNAT / Tailscale / NetBird
    "169.254.0.0/16"
    "224.0.0.0/4"
    "255.255.255.255/32"
  ];

  lanCidrsV6 = [
    "fe80::/10"
    "fc00::/7"
    "ff00::/8"
  ];

  splitIpFamilies =
    addrs:
    let
      part = lib.partition (lib.hasInfix ":") addrs;
    in
    {
      v4 = part.wrong;
      v6 = part.right;
    };

  portMappingType = lib.types.submodule (
    { config, ... }:
    {
      options = {
        from = lib.mkOption {
          type = lib.types.port;
          description = "Host port to listen on.";
        };
        to = lib.mkOption {
          type = lib.types.port;
          default = config.from;
          description = "Target port inside the AirVPN namespace (defaults to `from`).";
        };
        listenAddress = lib.mkOption {
          type = lib.types.str;
          default = "127.0.0.1";
          description = "Host address to bind (127.0.0.1 for local-only, 0.0.0.0 for LAN).";
        };
        protocol = lib.mkOption {
          type = lib.types.enum [
            "tcp"
            "udp"
          ];
          default = "tcp";
          description = "Transport protocol to proxy.";
        };
        openFirewall = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = "Open the host port in networking.firewall.";
        };
      };
    }
  );

  inboundForwardType = lib.types.submodule (
    { config, ... }:
    {
      options = {
        from = lib.mkOption {
          type = lib.types.port;
          description = "Public AirVPN forwarded port arriving on the WireGuard interface.";
        };
        to = lib.mkOption {
          type = lib.types.port;
          default = config.from;
          description = "Target port on the host (reached via `confinement.hostIp4`).";
        };
        protocol = lib.mkOption {
          type = lib.types.enum [
            "tcp"
            "udp"
          ];
          default = "udp";
          description = "Transport protocol to forward from AirVPN to the host.";
        };
      };
    }
  );

  # Bash helper to delete ip policy rules in an inclusive priority range [minPref, maxPref].
  clearPolicyRulesFn = minPref: maxPref: ''
    clear_policy_rules() {
      local family="$1"
      local pref
      while read -r pref; do
        [[ -n "$pref" ]] && ip "$family" rule del pref "$pref" 2>/dev/null || true
      done < <(ip "$family" rule show | awk -F: '$1 >= ${toString minPref} && $1 <= ${toString maxPref} { print $1 }' | sort -rn)
    }
  '';

  # Bash snippet that hides host nscd and systemd-resolved sockets inside a private mount
  # namespace so glibc resolves exclusively via /etc/netns/<ns>/resolv.conf.
  isolateDnsSocketsCmd = ''
    if [[ -d /run/nscd ]]; then
      ${pkgs.util-linux}/bin/mount -t tmpfs -o mode=0000,size=1k tmpfs /run/nscd 2>/dev/null || true
    fi
    if [[ -S /run/systemd/resolve/io.systemd.Resolve ]]; then
      ${pkgs.util-linux}/bin/mount --bind /dev/null /run/systemd/resolve/io.systemd.Resolve 2>/dev/null || true
    fi
  '';

  # Names of internal AirVPN units excluded when scanning systemd.services for vpnConfinement.
  internalUnitNames = [
    "airvpn-netns"
    "airvpn-full-tunnel"
    "airvpn-exit-node"
    "airvpn-proxies"
  ];

  # Aggregate confined services, OCI containers, port mappings, and forwarded ports from
  # both centralized options and per-unit `vpnConfinement` submodules.
  collectConfinements =
    config:
    let
      cfg = config.custom.services.airvpn;
      ns = cfg.confinement;

      svcConfinements = lib.filterAttrs (
        name: svc: !(lib.elem name internalUnitNames) && (svc.vpnConfinement.enable or false)
      ) config.systemd.services;

      ociConfinements = lib.filterAttrs (
        _: c: c.vpnConfinement.enable or false
      ) config.virtualisation.oci-containers.containers;

      svcNames = lib.unique (ns.services ++ builtins.attrNames svcConfinements);
      ociNames = lib.unique (ns.ociContainers ++ builtins.attrNames ociConfinements);

      portMappings =
        ns.portMappings
        ++ lib.concatMap (s: s.vpnConfinement.portMappings) (builtins.attrValues svcConfinements)
        ++ lib.concatMap (c: c.vpnConfinement.portMappings) (builtins.attrValues ociConfinements);

      forwardedPorts = lib.unique (
        cfg.forwardedPorts
        ++ lib.concatMap (s: s.vpnConfinement.forwardedPorts) (builtins.attrValues svcConfinements)
        ++ lib.concatMap (c: c.vpnConfinement.forwardedPorts) (builtins.attrValues ociConfinements)
      );

      hasPersistentConsumers = svcNames != [ ] || ociNames != [ ] || cfg.inboundForwards != [ ];

      needsBootNetns =
        hasPersistentConsumers
        || (cfg.fullTunnel.enable && cfg.fullTunnel.autoStart)
        || (cfg.exitNode.enable && cfg.exitNode.autoStart);
    in
    {
      inherit
        svcConfinements
        ociConfinements
        svcNames
        ociNames
        portMappings
        forwardedPorts
        hasPersistentConsumers
        needsBootNetns
        ;
    };
in
{
  wgFwmark = 51821;
  bypassFwmark = 51822;
  routingTable = 51821;
  exitNodeTable = 51822;

  inherit
    lanCidrsV4
    lanCidrsV6
    splitIpFamilies
    portMappingType
    inboundForwardType
    clearPolicyRulesFn
    isolateDnsSocketsCmd
    internalUnitNames
    collectConfinements
    ;
}
