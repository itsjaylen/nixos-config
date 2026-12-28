# ⚙️ Server Services (Bare Metal)

Bare-metal services for `server` (`192.168.50.188`) live under `hosts/server/services/`, separated into four domains. Stateless web workloads are deployed in K3s instead (see [docs/k3s.md](./k3s.md)).

[⬅️ Back to README](../README.md)

---

## 💾 Data & Backups (`hosts/server/services/data/`)

| Service | File | Ports | Notes |
|---|---|---|---|
| 🐘 **PostgreSQL 16** | `postgresql.nix` | `5432` | Shared DB for `gitea`, `immich`, `slopuploader`, `kaneo`, `aiometadata`, `aiostreams`, `twitch-event-listener`, `aglaea` (LAN + K3s pod CIDR `10.42.0.0/16`) |
| ⚡ **Redis** | `redis.nix` | `6379` (local) | Shared cache used by Immich (DB 0), AIOMetadata (DB 1), AIOStreams (DB 2), and Aglaea (DB 3) |
| 🏛️ **ClickHouse** | `clickhouse.nix` | `8123`, `9000`, `9363` | Columnar DB for Rustlog + Prometheus metrics endpoint (`:9363`) |
| 🪣 **Garage v2** | `garage.nix` | `3900` (S3), `3901` (RPC) | S3-compatible object storage with declarative `garage-init` key & bucket provisioning |
| 📁 **FileBrowser Quantum** | `filebrowser.nix` | `8085` | Modern web file manager (`pkgs.filebrowser-quantum`) serving `/srv/files` (SOPS `filebrowser/admin_password` via `LoadCredential`, proxied by Traefik at `https://files.arpa`) |
| 🛡️ **Restic** | `restic.nix` | — | Daily 02:00 backups to Garage (`pg_dumpall`, Gitea, Immich, OBS, Minecraft, IngestGo, NixOS config) + `restic-garage` Fish alias |

---

## 🌐 Core Infrastructure (`hosts/server/services/infra/`)

| Service | File | Ports | Notes |
|---|---|---|---|
| 🛡️ **AdGuard Home** | `adguard.nix` | `53` (TCP/UDP), `3005` | LAN DNS + ad blocking + `.arpa` rewrites (`home`, `git`, `files`, `adguard`, `grafana`, `prometheus`, `immich`, `obs`, `ingest`, `rustlog`, `twitch`, `aglaea`, `s3`, `mc`, `aio`, `streams`, `qbit`, plus `netbird.itsjaylen.com` -> `192.168.50.188`) |
| 🐙 **Gitea + Actions Runner** | `gitea.nix` | `3000`, `2222` | Self-hosted Git forge (also the upstream GitRepository for Flux) + host runner |
| 🐦 **NetBird Server + Dashboard** | `netbird.nix` | `8082`, `8083` (TCP); `3478` (UDP STUN) | Self-hosted combined NetBird control plane + embedded IdP + web UI (`https://netbird.itsjaylen.com`, proxied by K3s Traefik) |
| ⚡ **Nix Cache (`ncps`) & Remote Builder** | `modules/nixos/services/nix-cache.nix` | `8501` (TCP), `22` (SSH) | Tier-2 pull-through Nix binary cache (`/var/lib/ncps`, 50G LRU cap, `/metrics`) & fallback `nix-builder` behind `compute` |

---

## 📊 Monitoring & Logging (`hosts/server/services/monitoring/`)

| Service | File | Ports | Notes |
|---|---|---|---|
| 📈 **Grafana** | `grafana.nix` | `3001` | Dashboards pre-provisioned with **K3s Prometheus** (`:30090`) and **Loki** (`:3100`) |
| 📜 **Loki + Alloy** | `loki.nix` | `3100` | Log aggregation; Grafana Alloy ships `systemd-journal` logs locally |
| 📡 **Prometheus + Exporters** | `prometheus.nix` | `9090`, `9187`, `30090` | `postgres_exporter` (`0.0.0.0:9187`), host Prometheus (`:9090`) scraping `server`, `compute`, `k3s-agent`, Gitea, Postgres, ClickHouse. Node exporter (`:9100`) is provided by `profiles.server`. |

---

## 🎬 Media, Streaming & Gaming (`hosts/server/services/media/`)

| Service | File | Ports | Notes |
|---|---|---|---|
| 📸 **Immich** | `immich.nix` | `2283` | Photo & video backup (PostgreSQL + Redis) |
| 🎥 **MediaMTX** | `mediamtx.nix` | `1935`, `8554`, `8888`, `8889`, `9997` (TCP); `8189`, `8890` (UDP) | RTMP/RTSP/HLS/WebRTC/SRT media router |
| 🎬 **Headless OBS** | `obs.nix` | `6081`, `4455` | Podman container (`obs-distroav:intel`) with `/dev/dri` hardware acceleration |
| 🧲 **qBittorrent** | `qbittorrent.nix` | `8090` | AirVPN-confined torrent client via `vpnConfinement` saving to `/srv/files/torrents` (shared with FileBrowser, proxied at `https://qbit.arpa`) |
| 📥 **IngestGo** | `ingestgo.nix` | `7070` | Stream ingest controller talking to local MediaMTX & OBS via `LoadCredential` |
| 💬 **Rustlog** | `rustlog.nix` | `8025` | Twitch IRC logger (built from `pkgs/rustlog`) writing to ClickHouse |
| 📊 **Twitch Event Listener** | `twitch-event-listener.nix` | `8026` | Twitch chat gift & event analytics web UI + split scraper worker (PostgreSQL via peer auth + local Rustlog `127.0.0.1:8025` + SOPS `twitch-event-listener/env`, proxied at `https://twitch.arpa`) |
| 🤖 **Koray (Aglaea)** | `aglaea.nix` | `5566` | Modular Twitch bot + 11 plugins + Svelte 5 dashboard (PostgreSQL via peer auth + shared `redis-main` DB 3 + local Rustlog `127.0.0.1:8025` + SOPS `aglaea/env`, public at `https://bot.itsjaylen.com` / LAN `https://aglaea.arpa`, Prometheus `/metrics`) |
| 🎬 **AIOMetadata** | `aiometadata.nix` | `3232` | Stremio metadata addon (PostgreSQL via peer auth + shared `redis-main` DB 1 + local LumiereDB on `127.0.0.1:8000` + SOPS `aiometadata/env`) |
| 📡 **AIOStreams** | `aiostreams.nix` | `3233` | Stremio super-addon (PostgreSQL via peer auth + shared `redis-main` DB 2 + `ffprobe`/`mimalloc` + SOPS `aiostreams/env`, proxied at `streams.arpa` / `https://aiostreams.itsjaylen.com`) |
| ⛏️ **Minecraft** | `minecraft/` | `25565–25567`, `8100` | `nix-minecraft` servers (`youer` active; `vanilla`, `modded`, `cobblemon`, `packwiztest` templates preserved) |
