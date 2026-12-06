![NixOS](https://img.shields.io/badge/NixOS-unstable-5277C3?logo=nixos&logoColor=white)
![Flakes](https://img.shields.io/badge/Flakes-enabled-success?logo=nixos&logoColor=white)
![K3s + Flux](https://img.shields.io/badge/K3s-Flux_GitOps-326CE5?logo=kubernetes&logoColor=white)
![SOPS](https://img.shields.io/badge/Secrets-SOPS_+_Age-orange)
![Format](https://img.shields.io/badge/Format-treefmt-blueviolet)

# 🏔️ SlopOS — Modular NixOS & Homelab Flake

> A clean, modular NixOS flake managing workstations, headless homelab servers, Home Manager, custom packages, Flux-synced K3s workloads, and least-privilege SOPS secrets.

---

## 📚 Documentation

Jump into the deep-dive guides under [`docs/`](./docs/):

| Guide | What's Inside |
|---|---|
| 🧩 [**Architecture & Modules**](./docs/architecture.md) | `modules/nixos/` (`custom.*` options & profiles), `modules/home/` domains, custom `pkgs/` |
| 🖥️ [**Hosts**](./docs/hosts.md) | All 5 hosts (`desktop`, `laptop`, `server`, `k3s-agent`, `compute`), kernels, bootloaders, adding hosts |
| ⚙️ [**Server Services**](./docs/services.md) | Bare-metal services (`data/`, `infra/`, `monitoring/`, `media/`, `minecraft/`) & ports |
| ☸️ [**K3s & Flux GitOps**](./docs/k3s.md) | Cluster topology, `cloudflared`, `slopuploader`, `homepage`, LAN `.arpa` Traefik routes, unified Prometheus monitoring |
| 🔐 [**Secrets (SOPS)**](./docs/secrets.md) | Least-privilege split secret layout, `.sops.yaml` key groups, editing & rotating keys |

---

## 🖥️ Hosts at a Glance

| Host | Profile | Role | Monitoring |
|---|---|---|---|
| 🖥️ **`desktop`** | `workstation` | Daily driver — Niri Wayland, NVIDIA OGKM, Steam/Gaming, Winchain | — |
| 💻 **`laptop`** | `workstation` | Portable Niri workstation — Intel modesetting, TLP/UPower power module | — |
| 🗄️ **`server`** | `server` | Homelab hub (`192.168.50.188`) — K3s control plane, Postgres, Garage, Gitea, Grafana, Immich, Minecraft | ✅ Node + Postgres + Prometheus |
| ☸️ **`k3s-agent`** | `server` | K3s worker node (`role=small-services`), GRUB bootloader, Flannel CNI | ✅ `node_exporter` (`:9100`) |
| 🧮 **`compute`** | `server` | GPU compute & K3s worker (`192.168.50.232`) — NVIDIA 1660 Super + CUDA | ✅ `node_exporter` (`:9100`) |

---

## 🗂️ Repository Layout

```text
.
├── flake.nix              # ❄️ Clean mkHost builder + custom packages + treefmt
├── .sops.yaml             # 🔑 Least-privilege age recipient rules
├── docs/                  # 📚 Deep-dive documentation
├── hosts/                 # 🖥️ Thin host entrypoints + server service domains
│   ├── desktop/
│   ├── laptop/
│   ├── server/services/   #   └── data/, infra/, media/, monitoring/
│   ├── k3s-agent/
│   └── compute/
├── modules/
│   ├── nixos/             # 🧩 core/, hardware/, desktop/, services/, profiles/
│   └── home/              # 🏠 shell/, dev/, desktop/, apps/, packages/
├── manifests/             # ☸️ Flux-synced K3s manifests (apps/, monitoring/)
├── pkgs/                  # 📦 Custom derivations (maple-mono-custom, rustlog, swiftdl)
├── secrets/               # 🔐 Scoped SOPS files (common, workstation, k3s, server/*)
└── scripts/               # 📜 Cluster & deploy helpers
```

---

## 🚀 Quick Start

```fish
# 🧪 Test changes on current host (reverts on reboot)
nh os test

# ⚡ Build and switch current host
nh os switch

# 🚀 Deploy headless servers remotely from desktop (with magic rollback)
deploy .#server
deploy .#compute
deploy .#k3s-agent
deploy # all 3 servers

# 🔍 Dry-build any host without switching
nixos-rebuild dry-build --flake .#server

# 💻 Boot a disposable QEMU VM to test changes
./install.sh vm laptop

# 🔐 Edit scoped secrets
sops secrets/server/apps.yaml

# 🧹 Format & check for dead Nix code
nix fmt
```
