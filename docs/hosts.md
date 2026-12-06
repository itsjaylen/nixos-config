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

### 🧮 `compute` (`hosts/compute/`)
- **LAN IP**: `192.168.50.232`
- **Profile**: `server` (headless, `/tmp` on disk, Prometheus `node_exporter` on `:9100`)
- **GPU**: NVIDIA GTX 1660 Super (`open = true`), CUDA toolkit, and `nvidia-container-toolkit` (`custom.hardware.nvidia.cuda.enable = true`)
- **Nix Cache & Remote Builder**: `ncps` pull-through binary cache (`:8501`, `/var/lib/ncps`, 50G LRU cap) + `nix-builder` SSH remote build server for other hosts (`laptop`, `server`, `k3s-agent`; `desktop` opts out of remote builds)
- **K3s**: Agent joining `https://192.168.50.188:6443` with label `role=small-services`

---

## ⚡ Nix Cache & Remote Builder (`compute`)

Configured via `custom.services.nixCache` (`modules/nixos/services/nix-cache.nix`):

- **Binary cache (`ncps`)**: All hosts query `http://192.168.50.232:8501?priority=10` first (`http://127.0.0.1:8501?priority=10` on `compute`). Upstream signatures pass through directly (`signNarinfo = false`). If `compute` is down or `laptop` is off-LAN, Nix hits `connect-timeout = 5` and automatically falls back to `cache.nixos.org`, Cachix, and Chaotic Nyx.
- **Remote builds (`ssh-ng://nix-builder@nix-builder-compute`)**: Enabled on `laptop`, `server`, and `k3s-agent` (disabled on `desktop` and `compute`). Client hosts evaluate flakes/Home Manager locally and ship only self-contained `.drv` build recipes to `compute`, which fetches build dependencies via its local `ncps` (`builders-use-substitutes = true`). If `compute` is unreachable, SSH times out after 5 seconds (`ConnectTimeout 5`) and Nix automatically falls back to local builds.
- **Per-host overrides**:
  - `custom.services.nixCache.builder.client.enable = false;` — Keep LAN caching, disable remote builds (used on `desktop`).
  - `custom.services.nixCache.client.enable = false;` — Disable the LAN `ncps` substituter entirely on a host.
- **One-off CLI bypasses**:
  ```fish
  # Skip remote builds for a single switch (build locally)
  nh os switch -- --builders ""

  # Skip compute's ncps cache for a single switch
  nh os switch -- --substituters "https://cache.nixos.org https://nix-community.cachix.org https://nix-gaming.cachix.org https://noctalia.cachix.org https://nyx-cache.chaotic.cx"
  ```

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
