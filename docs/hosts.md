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
- **Nix Cache & Remote Builder**: `ncps` pull-through binary cache (`:8501`, `/var/lib/ncps`, 50G LRU cap) + `nix-builder` SSH remote build server for all other hosts
- **K3s**: Agent joining `https://192.168.50.188:6443` with label `role=small-services`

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
