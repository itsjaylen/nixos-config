# ☸️ Kubernetes (K3s) & Flux GitOps

The homelab runs a 3-node K3s cluster managed declaratively through **Flux CD**, automatically reconciling everything under `manifests/` from the `main` branch of your local Gitea instance.

[⬅️ Back to README](../README.md)

---

## 🗺️ Cluster Topology

| Node | Role | Labels | Key Workloads |
|---|---|---|---|
| 🗄️ `server` (`192.168.50.188`) | Control plane (`server`) | — | API server (`:6443`), Traefik, Flux controllers, bare-metal stateful services |
| ☸️ `k3s-agent` | Worker (`agent`) | `role=small-services` | Lightweight web apps (`slopuploader`, `homepage`) |
| 🧮 `compute` (`192.168.50.232`) | Worker (`agent`) | `role=small-services` | Preferred node for `cloudflared`, GPU/compute workloads |

---

## 🧭 What Lives in K3s vs. Bare-Metal NixOS

- **In K3s (`manifests/`)** — Stateless apps, ingress routing, tunnels, dashboards, and cluster-wide monitoring:
  - ☁️ `apps/cloudflared.yaml` — 2-replica Cloudflare Tunnel Daemon
  - 📤 `apps/slopuploader.yaml` — File uploader (scheduled on `role=small-services`, NodePort `30080`)
  - 🏠 `apps/homepage.yaml` — Central frosted-glass homelab dashboard with live K3s/Prometheus/Minecraft widgets (RBAC + ConfigMap + Deployment on `role=small-services`, NodePort `30089`, Traefik `home.arpa`)
  - 🔀 `apps/lan-routes.yaml` — `ExternalName` Services + Traefik `IngressRoute`s (HTTP + self-signed HTTPS via `tls: {}`) for `files.arpa`, `adguard.arpa`, `grafana.arpa`, `prometheus.arpa`, `immich.arpa`, `obs.arpa`, `ingest.arpa`, `rustlog.arpa`, `twitch.arpa`, `s3.arpa`, `mc.arpa`, `aio.arpa`, and `streams.arpa`
  - 🐙 `apps/gitea.yaml` — ExternalName + Traefik `IngressRoute` (`git.arpa` -> `192.168.50.188:3000`)
  - 🐦 `apps/netbird.yaml` — ExternalName + Traefik `IngressRoute` (`netbird.itsjaylen.com` -> `192.168.50.188:8082` h2c/HTTP + `:8083` dashboard, Let's Encrypt TLS)
  - 🚦 `apps/traefik-config.yaml` — Enables `allowExternalNameServices` + Let's Encrypt TLS-ALPN-01 certResolver (`letsencrypt`) with persistent `/data/acme.json` in Traefik
  - ⚖️ `descheduler.yaml` — Keeps pods balanced according to affinity rules every 10 minutes
  - 📊 `monitoring/kube-prometheus-stack.yaml` — Cluster Prometheus (NodePort `30090`)

- **On Bare-Metal NixOS (`hosts/server/services/`)** — Core databases (`postgresql`, `redis`, `clickhouse`, `garage`), bootstrap dependencies (`gitea` which Flux syncs from, `adguard` DNS on `:53`), host backup jobs (`restic`), hardware-bound containers (`obs` with `/dev/dri`), and large local media/game storage (`immich`, `minecraft`).

---

## 📊 Unified Prometheus Monitoring

Every non-workstation host (`server`, `k3s-agent`, `compute`) automatically runs NixOS `services.prometheus.exporters.node` on `0.0.0.0:9100` (via `custom.profiles.server`), while `desktop` and `laptop` do not.

`manifests/monitoring/kube-prometheus-stack.yaml` configures `additionalScrapeConfigs` to:

1. **Auto-discover every cluster node** via `kubernetes_sd_configs` (`role: node`) and scrape `<node-ip>:9100` with `instance=<node-name>` — adding a future K3s node starts monitoring it automatically with zero IP hardcoding.
2. **Scrape `server`'s bare-metal service exporters**:
   - Gitea (`192.168.50.188:3000`)
   - PostgreSQL exporter (`192.168.50.188:9187`)
   - ClickHouse (`192.168.50.188:9363`)

Grafana (`http://192.168.50.188:3001`) is pre-provisioned with **K3s Prometheus** (`http://192.168.50.188:30090`) as its default datasource and **Loki** (`http://127.0.0.1:3100`) for logs.

---

## 🛠️ Common K3s / Flux Operations

```fish
# Check Flux reconciliation status
flux get all -A

# Force immediate Git sync after pushing to main
flux reconcile source git flux-system
flux reconcile kustomization flux-system

# Push/rotate SlopUploader K8s secrets from SOPS
sudo ./scripts/deploy-slopuploader.sh
```
