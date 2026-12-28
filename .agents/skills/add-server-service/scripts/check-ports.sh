#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
cd "$REPO_ROOT"

echo "=== Firewall Ports (hosts/server + modules/nixos) ==="
rg -n --glob '*.nix' 'allowed(TCP|UDP)Port|port\s*=\s*[0-9]+|listenAddress' hosts/server modules/nixos/services modules/nixos/profiles/server.nix 2>/dev/null | sort

echo
echo "=== Traefik .arpa & External Hostnames (manifests/apps) ==="
rg -n 'Host\(`[^`]+`\)|nodePort:\s*[0-9]+|targetPort:\s*[0-9]+' manifests/apps 2>/dev/null || true

echo
echo "=== AdGuard DNS Rewrites (hosts/server/services/infra/adguard.nix) ==="
rg -n 'domain\s*=' hosts/server/services/infra/adguard.nix 2>/dev/null || true

echo
echo "=== PostgreSQL Databases (hosts/server/services/data/postgresql.nix) ==="
rg -n -A 15 'ensureDatabases' hosts/server/services/data/postgresql.nix 2>/dev/null || true

echo
echo "=== Redis DB Usage (hosts/server/services) ==="
rg -n 'redis|REDIS|6379' hosts/server/services 2>/dev/null || true
