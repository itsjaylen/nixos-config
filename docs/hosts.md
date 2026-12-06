# 🖥️ Hosts

Every host lives under `hosts/<name>/` with a thin declarative `default.nix` and its machine-specific `hardware-configuration.nix`.

[⬅️ Back to README](../README.md)

---

## 📋 Host Matrix

| Host | Profile | Kernel | Bootloader | GPU | Prometheus | K3s Role |
|---|---|---|---|---|---|---|
| 🖥️ `desktop` | `workstation` | `cachyos-gcc` | `systemd-boot` + Winchain | NVIDIA (custom OGKM) | ❌ No | — |
| 💻 `laptop` | `workstation` | `latest` | `systemd-boot` | Intel (`modesetting`) | ❌ No | — |
| 🗄️ `server` | `server` | `latest` | `systemd-boot` | Intel iGPU (OBS `/dev/dri`) | ✅ `node` + `postgres` + Prometheus | `server` |
| ☸️ `k3s-agent` | `server` | `latest` | `grub` (`/dev/sda`) | — | ✅ `node_exporter` (`:9100`) | `agent` |
| 🧮 `compute` | `server` | `latest` | `systemd-boot` | NVIDIA 1660 Super + CUDA | ✅ `node_exporter` (`:9100`) | `agent` |

---

## 🔍 Host Details

### 🖥️ `desktop` (`hosts/desktop/`)
- **Profile**: `workstation` (full Niri Wayland desktop + Home Manager)
- **Special config**:
  - `nvidia-ogkm.nix` — Custom NVIDIA `620.70.06` open kernel module build with patch hook
  - `elden-ring.nix` — Elden Ring Convergence mod manager
  - `custom.boot.winchain` — Dual-boot Windows chainloading via `systemd-boot`
  - `custom.services.nixCache.builder.client.enable = false` — Builds locally (faster than `compute`) while still using `compute`'s LAN `ncps` binary cache
  - `powerManagement.cpuFreqGovernor = "performance"`

### 💻 `laptop` (`hosts/laptop/`)
- **Profile**: `workstation` (full Niri Wayland desktop + Home Manager)
- **Special config**:
  - `custom.hardware.nvidia.enable = false` + `modesetting`/`fbdev` drivers
  - `custom.hardware.laptopPower = { enable = true; maxPerformance = true; }` (TLP + UPower + `acpi_call` + brightness tools)
  - `virtualisation.vmVariant` configured with 4 GB RAM, 4 cores, VirtIO GL, and auto-login for fast `nixos-rebuild build-vm` testing

### 🗄️ `server` (`hosts/server/`)
- **LAN IP**: `192.168.50.188`
- **Profile**: `server` (headless, `/tmp` on disk, Prometheus `node_exporter` on `:9100`)
- **Role**: Primary homelab server + K3s control plane (`role = "server"`, Flannel CNI) + Syncthing + Tailscale SSH
- **Services**: See [docs/services.md](./services.md)

### ☸️ `k3s-agent` (`hosts/k3s-agent/`)
- **Profile**: `server` (headless, `/tmp` on disk, Prometheus `node_exporter` on `:9100`)
- **Bootloader**: GRUB on `/dev/sda` (`custom.boot.loader = "grub"`)
- **K3s**: Agent joining `https://192.168.50.188:6443` with label `role=small-services`, memory reservation/eviction guardrails, Flannel on `enp7s0`, plus `kubectl` & `cri-tools`
- **Extra Ports**: TCP `30080` (SlopUploader NodePort), TCP `30089` (Homepage NodePort)
- **HDD Tuning**: Disables synchronous `auto-optimise-store` to avoid random-IOPS stalls on its spinning HDD, running `nix.optimise` weekly in the background instead (alongside `nh.clean` GC)

### 🧮 `compute` (`hosts/compute/`)
- **LAN IP**: `192.168.50.232`
- **Profile**: `server` (headless, `/tmp` on disk, Prometheus `node_exporter` on `:9100`)
- **GPU**: NVIDIA GTX 1660 Super (`open = true`), CUDA toolkit, and `nvidia-container-toolkit` (`custom.hardware.nvidia.cuda.enable = true`)
- **Nix Cache & Remote Builder**: Tier-1 `ncps` pull-through binary cache (`:8501`, `/var/lib/ncps`, 50G LRU cap, chained through `server` so both stay warm) + primary `nix-builder` SSH remote build server (`16` jobs)
- **K3s**: Agent joining `https://192.168.50.188:6443` with label `role=small-services`

---

## ⚡ Nix Cache & Remote Builders (`compute` → `server` → upstream/local)

Configured via `custom.services.nixCache` (`modules/nixos/services/nix-cache.nix`):

- **Binary cache trickle (`ncps`, port `8501`)**:
  1. `compute` (`192.168.50.232:8501`, `priority=10`) — queried first; cold misses chain through `server:8501` before hitting internet upstreams so **both** `compute` and `server` stay warm.
  2. `server` (`192.168.50.188:8501`, `priority=20`) — queried second if `compute` is down.
  3. Upstream (`cache.nixos.org`, Cachix, Chaotic Nyx) — queried if both `compute` and `server` are down or `laptop` is off-LAN (`connect-timeout = 5`, `fallback = true`).
  - Upstream signatures pass straight through (`signNarinfo = false`), so no extra cache signing keys are required.
- **Remote builder trickle (`ssh-ng://nix-builder@...`)**:
  1. `compute` (`16` jobs, `speedFactor = 4`) — preferred first.
  2. `server` (`12` jobs, `speedFactor = 2`) — fallback if `compute` is down or saturated.
  3. `localhost` (`speedFactor = 1`) — final fallback if both are unreachable (`ConnectTimeout 5`).
  - Active on `laptop` and `k3s-agent` (`compute` → `server` → local), and `server` (`compute` → local). Disabled on `desktop` (faster locally) and `compute` (primary builder).
  - Client hosts evaluate flakes/Home Manager locally and ship only self-contained `.drv` build recipes; builders pull dependencies via their local `ncps` (`builders-use-substitutes = true`).
- **Per-host overrides**:
  - `custom.services.nixCache.builder.client.enable = false;` — Keep LAN caching, disable remote builds (used on `desktop` and `compute`).
  - `custom.services.nixCache.client.enable = false;` — Disable the LAN `ncps` substituters on a host.
- **One-off CLI bypasses**:
  ```fish
  # Skip remote builds for a single switch (build locally)
  nh os switch -- --builders ""

  # Skip LAN ncps caches for a single switch
  nh os switch -- --substituters "https://cache.nixos.org https://nix-community.cachix.org https://nix-gaming.cachix.org https://noctalia.cachix.org https://nyx-cache.chaotic.cx"
  ```

---

## 🚀 Remote Deployments (`deploy-rs`)

Headless servers (`server`, `compute`, `k3s-agent`) are configured as `deploy.nodes` in `flake.nix` using key-only `root` SSH (`PermitRootLogin = "prohibit-password"` in `profiles.server`, `autoRollback = true`, `magicRollback = true`, `confirmTimeout = 60`). Workstations (`desktop`, `laptop`) keep `PermitRootLogin = "no"` and continue using local `nh os switch`.

```fish
# Deploy a single server from desktop (builds locally, pushes closure over key-only SSH)
deploy .#k3s-agent
deploy .#compute
deploy .#server

# Deploy all 3 servers with zero password prompts
deploy

# Skip magic rollback for a single run if intentionally changing SSH/network interfaces
deploy --magic-rollback false .#server
```

- **First-time bootstrap on a server that doesn't yet have `PermitRootLogin = "prohibit-password"`**: run once with `deploy --ssh-user jaylen --interactive-sudo true .#<host>` (or switch locally once), after which plain `deploy` works passwordlessly via SSH keys.

---

## 🛠️ Managing `hardware-configuration.nix`

Each host stores its own `hosts/<name>/hardware-configuration.nix` (excluded from `treefmt` so CI never reformats it).

- **`./install.sh update`** automatically preserves any local `hardware-configuration.nix` across `git pull --rebase --autostash`, and detects placeholder UUIDs on non-`desktop` hosts.
- **`./install.sh save-hw`** commits a machine's real `hardware-configuration.nix` to Git so future updates stay completely clean without local diffs.
- **`./install.sh refresh-hw`** regenerates `hosts/<name>/hardware-configuration.nix` from `nixos-generate-config`.

---

## ➕ Adding a New Host

1. Create `hosts/<new-host>/default.nix` and generate `hardware-configuration.nix`:
   ```fish
   mkdir -p hosts/<new-host>
   nixos-generate-config --show-hardware-config > hosts/<new-host>/hardware-configuration.nix
   ```
2. Pick a profile (`custom.profiles.workstation.enable = true;` or `custom.profiles.server.enable = true;`) and add host-specific toggles.
3. Add `"<new-host>"` to the `nixosConfigurations` host list in `flake.nix`.
4. Add its SSH-derived age public key to `.sops.yaml` and run `sops updatekeys` on the secret files it needs (see [docs/secrets.md](./secrets.md)).
