# Server Bare-Metal Services Rules (`hosts/server/`)

`server` (`192.168.50.188`) is the stateful homelab hub and K3s control plane.

## Domain Organization

Place services under the right domain and import them in that folder's `default.nix`:
- `services/data/`: Databases, storage, file management, backups (`postgresql`, `redis`, `clickhouse`, `garage`, `filebrowser`, `restic`, `backrest`).
- `services/infra/`: Core network/forge/identity (`adguard`, `gitea`, `netbird`).
- `services/media/`: Media, streaming, torrents, gaming (`immich`, `mediamtx`, `obs`, `qbittorrent`, `ingestgo`, `rustlog`, `twitch-event-listener`, `aiometadata`, `aiostreams`, `minecraft/`).
- `services/monitoring/`: Observability (`grafana`, `loki`, `prometheus`).

## Service Hardening Checklist (Required for New Custom Services)

Follow the pattern in `hosts/server/services/data/filebrowser.nix`:
- Dedicated system user/group (`isSystemUser = true;`) unless upstream module manages it.
- Secrets via `sops.secrets` (scoped to `secrets/server/{apps,infra,monitoring}.yaml`) + `sops.templates` (`owner = "root"; mode = "0400";`) + systemd `LoadCredential` + `restartTriggers`.
- Systemd sandboxing directives:
  - `ProtectSystem = "strict";`
  - `ProtectHome = true;`
  - `NoNewPrivileges = true;`
  - `PrivateTmp = true;`
  - `StateDirectory` / `CacheDirectory` instead of broad `ReadWritePaths`.
  - Add `PrivateDevices = true;`, `ProtectKernelTunables = true;`, `ProtectControlGroups = true;`, `RestrictSUIDSGID = true;` whenever compatible.
- AirVPN isolation: if a service/container needs VPN egress, enable `vpnConfinement.enable = true;` (uses `custom.services.airvpn` on `us3`, disjoint from desktop/laptop `ca3`).
- Local databases (`postgresql`, `redis`, `clickhouse`): intentionally kept strictly LAN/local-only and never published externally; do not flag or alter their local password/bind setup unless explicitly asked.

## Wiring Checklist When Adding a Web Service

1. Run `bash .agents/skills/add-server-service/scripts/check-ports.sh` to verify zero TCP/UDP port, `.arpa`, Postgres DB, or Redis DB collisions.
2. Open only strictly needed firewall ports (`networking.firewall.allowedTCPPorts`), or bind to `127.0.0.1` if only accessed locally.
3. Add DNS rewrite in `hosts/server/services/infra/adguard.nix` (`<name>.arpa` -> `192.168.50.188`).
4. Add ExternalName Service + Traefik `IngressRoute` in `manifests/apps/lan-routes.yaml`.
5. Add dashboard card/health check in `manifests/apps/homepage.yaml` if user-facing.
6. Add persistent data path to `hosts/server/services/data/restic.nix` if stateful.
7. Document the service and port in `docs/services.md`.
