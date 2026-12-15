# 🧩 Architecture & Modules

This repository uses a single flake (`flake.nix`) with a shared `mkHost` helper. Every NixOS host imports `modules/nixos` once and composes behavior through typed `custom.*` options and high-level profiles.

[⬅️ Back to README](../README.md)

---

## 🏗️ Flake Entrypoint (`flake.nix`)

`mkHost` wires up every host cleanly:

- Imports `./modules/nixos` (shared core, hardware, services, and server profile modules)
- Imports `./hosts/<host>` (the thin host entrypoint)
- On workstation hosts (`desktop`, `laptop`), also imports `./modules/nixos/profiles/workstation.nix` (which pulls in `inputs.chaotic.nixosModules.default`, `modules/nixos/desktop/`, and Home Manager) so headless servers don't evaluate desktop modules
- Passes `specialArgs = { inherit self inputs username host; }`

Custom packages in `pkgs/` are exposed via `packages.x86_64-linux` and injected into every host through the overlay in `modules/nixos/core/nix.nix`:

| Package | Path | Description |
|---|---|---|
| 🔤 `maple-mono-custom` | `pkgs/maple-mono/` | Custom-built Maple Mono font (`cv66`, `ss05`, no tag ligatures) |
| 💬 `rustlog` | `pkgs/rustlog/` | Twitch IRC logging service + web UI |
| ⬇️ `swiftdl` | `pkgs/swiftdl/` | Download manager + browser native messaging host |

---

## 🖥️ NixOS System Modules (`modules/nixos/`)

```text
modules/nixos/
├── default.nix
├── core/         # Always active on every host
├── hardware/     # Option-gated hardware support
├── desktop/      # Option-gated Wayland/gaming/virtualization stack
├── services/     # Reusable cross-host services
└── profiles/     # High-level host presets
```

### ⚙️ Core (`modules/nixos/core/`)

Always enabled across all hosts:

| Module | Responsibility |
|---|---|
| `boot.nix` | Bootloader (`systemd-boot` or `grub`), optional `winchain`, `zramSwap`, `/tmp` tmpfs toggle |
| `locale.nix` | Timezone (`America/New_York`), locale (`en_US.UTF-8`), `stateVersion` |
| `network.nix` | Hostname, NetworkManager, base firewall (TCP 22) |
| `nix.nix` | Flakes, binary caches, custom `pkgs` overlay, `nh` automatic cleanup |
| `security.nix` | `sudo`, `rtkit`, and option-gated KWallet PAM (`custom.security.kwallet.enable`) |
| `services.nix` | `openssh`, `fstrim`, `fwupd`, `dbus`, `bootvine`, `logind` |
| `sops.nix` | `sops-nix` host SSH-key decryption + `secrets/common.yaml` |
| `user.nix` | Primary user, Fish shell, SSH authorized keys, linger, optional Home Manager |

### 🔌 Hardware (`modules/nixos/hardware/`)

| Option | Module | Notes |
|---|---|---|
| `custom.hardware.bluetooth.enable` | `bluetooth.nix` | Bluetooth + Blueman |
| `custom.hardware.graphics.enable` | `graphics.nix` | OpenGL/Vulkan, 32-bit, redistributable firmware |
| `custom.hardware.laptopPower.{enable,maxPerformance}` | `laptop-power.nix` | `upower`, `tlp` / `power-profiles-daemon`, `acpi_call`, brightness tools |
| `custom.hardware.nvidia.{enable,cuda.enable}` | `nvidia.nix` | Open kernel modules, modesetting, optional CUDA + `nvidia-container-toolkit` |
| `custom.hardware.piper.enable` | `piper.nix` | `ratbagd` + Piper mouse GUI |

### 🪟 Desktop (`modules/nixos/desktop/`)

| Option | Module | Notes |
|---|---|---|
| `custom.desktop.audio.enable` | `audio.nix` | PipeWire (Pulse, ALSA 32-bit, WirePlumber) |
| `custom.desktop.displayManager.enable` | `display-manager.nix` | Qt6 SDDM on Wayland, default session `niri`, libinput |
| `custom.desktop.flatpak.enable` | `flatpak.nix` | Flatpak with Wayland-only overrides (off by default) |
| `custom.desktop.fonts.enable` | `fonts.nix` | Maple Mono, Public Sans, Noto, JetBrains Mono Nerd Font |
| `custom.desktop.gaming.enable` | `gaming.nix` | Millennium Steam, Proton-GE, Gamescope, GameMode |
| `custom.desktop.programs.enable` | `programs.nix` | `dconf`, GnuPG agent, AppImage, `nix-ld`, `gvfs`, `udisks2`, `nm-applet` |
| `custom.desktop.torrent.enable` | `torrent.nix` | qBittorrent bound to `CloudflareWARP` + `workstation.yaml` secret |
| `custom.desktop.virtualization.enable` | `virtualization.nix` | Docker, libvirt/QEMU/KVM + `swtpm`, `virt-manager`, SPICE |
| `custom.desktop.wayland.enable` | `wayland.nix` | Niri, XWayland, Hyprland/GTK portals, `niri-session-manager` |

### 🌐 Cross-Host Services (`modules/nixos/services/`)

| Option | Module | Notes |
|---|---|---|
| `custom.services.k3s.*` | `k3s.nix` | Control plane (`server`) or worker (`agent`), Flannel CNI firewall, `secrets/k3s.yaml` |
| `custom.services.monitoring.nodeExporter.*` | `monitoring.nix` | Prometheus `node_exporter` (enabled by default on all `server` profile hosts) |
| `custom.services.netbird.*` | `netbird.nix` | NetBird mesh VPN client targeting `https://netbird.itsjaylen.com:443` (enabled by default on all hosts, optional SOPS `autoLogin`) |
| `custom.services.nixCache.*` | `nix-cache.nix` | Two-tier LAN `ncps` pull-through binary cache (`compute` -> `server` -> upstream) + SSH remote builders (`compute` -> `server` -> localhost) with automatic 5s fallback |
| `custom.services.rex.enable` | `rex.nix` | Rex terminal multiplexer + persistent per-user `systemd.user.services.rex` daemon & SSH terminfo guard (enabled by default on all hosts) |
| `custom.services.syncthing.enable` | `syncthing.nix` | Declarative Syncthing devices & `Shared` folder |
| `custom.services.tailscale.*` | `tailscale.nix` | Tailscale mesh VPN (enabled by default on all hosts) |

### 🎭 Profiles (`modules/nixos/profiles/`)

- **`custom.profiles.workstation.enable`**: Enables the full Niri desktop stack, audio, fonts, Bluetooth, Piper, KWallet, gaming, virtualization, torrent, Syncthing, Home Manager, and defaults to `linuxPackages_cachyos-gcc`.
- **`custom.profiles.server.enable`**: Headless server defaults — `linuxPackages_latest`, `/tmp` on disk (`tmpOnTmpfs = false`), SSH authorized key, systemd linger, Prometheus `node_exporter` on `0.0.0.0:9100` (with firewall open), HTTP/HTTPS firewall ports (`80`, `443`), and server CLI tools (`tmux`, `jq`, `htop`, `btop`, `fastfetch`, `fluxcd`).

---

## 🏠 Home Manager (`modules/home/`)

Loaded automatically when `custom.user.homeManager.enable = true` (workstations):

```text
modules/home/
├── default.nix
├── shell/      # Fish, Starship, Kitty, Rex Rune, FZF, Zoxide, Direnv, Bat, Btop, Fastfetch, Yazi, Superfile
├── dev/        # Git + Delta, Lazygit, Neovim, SSH client
├── desktop/    # Niri + Piri, Noctalia, GTK/Qt, KDE utilities, Swaylock, EasyEffects, XDG MIMEs
├── apps/       # Zen Browser + SwiftDL, Chatterino (Technorino), Discord, Lutris/Prism, Spicetify
└── packages/   # Split package lists: cli.nix, dev.nix, gui.nix (OBS + CUDA), nix.nix
```
