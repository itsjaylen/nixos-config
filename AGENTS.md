# SlopOS — Antigravity Workspace Rules

This repository is Jaylen's modular NixOS flake (**SlopOS**), managing 5 NixOS hosts, Home Manager, custom derivations, Flux-synced K3s manifests, and least-privilege SOPS secrets.

## Architecture & Invariants

- **Single Flake + Tack Pinning**: `flake.nix` has `inputs = { };` intentionally. All flake/fetch inputs are pinned via **Tack** in `.tack/pins.toml` and `.tack/pins.lock.json`.
  - **NEVER** run `nix flake update`. Use `tack look` / `tack update` (and `tack update --exclude=ingestgo,fmm` when off-LAN).
  - Keep `exclude_follow = ["nixpkgs"]` on binary-cached flakes (`chaotic`, `umbriel`, `luciole`, `zen-browser`, `nix-flatpak`, `rex`, `winchain`, `amethyst-mod-manager`) so Cachix/Nyx cache hits are preserved.
- **VCS (Colocated Jujutsu + Git)**: This repo uses `jj` colocated with `.git` (detached HEAD in `git status` is normal). Remember Nix flakes only see VCS-tracked files — newly created `.nix` files must be visible to Git/JJ (`git add -N <file>` or tracked by `jj`) before flake evaluation.
- **Host Matrix (`flake.nix`)**:
  - **Workstations** (`custom.profiles.workstation.enable` + Home Manager + `chaotic`):
    - `desktop`: Daily driver, Niri Wayland, custom NVIDIA OGKM (`hosts/desktop/nvidia-ogkm.nix`), Winchain dual-boot, local builds (`nixCache.builder.client.enable = false`).
    - `laptop`: Portable Niri workstation, Intel modesetting, `laptopPower`, `vmVariant` for QEMU testing.
  - **Headless Servers** (`custom.profiles.server.enable`, key-only `root` SSH for `deploy-rs`, Prometheus `node_exporter` on `:9100`):
    - `server` (`192.168.50.188`): Homelab hub, K3s control plane, bare-metal stateful services (`hosts/server/services/{data,infra,media,monitoring}`), Tier-2 `ncps` cache & fallback builder, AirVPN confinement + exit-node.
    - `compute` (`192.168.50.232`): GPU K3s worker (GTX 1660 Super + CUDA), Tier-1 `ncps` cache (`:8501`) + primary remote builder (`16` jobs).
    - `k3s-agent` (`192.168.50.239`): GRUB K3s worker (`role=small-services`), spinning HDD (`auto-optimise-store = false`, weekly optimize).
- **Module Boundaries**:
  - `modules/nixos/`: System modules composed via typed `custom.*` options (`core/`, `hardware/`, `desktop/`, `services/`, `profiles/`). Keep host files under `hosts/<name>/default.nix` thin and declarative.
  - `modules/home/`: Home Manager (`shell/`, `dev/`, `desktop/`, `apps/`, `packages/`), only evaluated on workstations.
  - `pkgs/`: Custom derivations (`discord-phoenix`, `sunbird`, `maple-mono-custom`, `rustlog`, `swiftdl`), overlaid in `modules/nixos/core/nix.nix`.
  - `manifests/`: Flux CD GitOps manifests auto-reconciled from `main` in Gitea.
  - `hosts/<name>/hardware-configuration.nix`: Excluded from `treefmt`; do not overwrite with another host's UUIDs.

## Security & Safety Non-Negotiables

1. **Secrets (SOPS + Age)**:
   - NEVER commit plaintext secrets, private keys, API tokens, or `.env` files.
   - NEVER edit `secrets/*.yaml` with raw text tools — always use `sops` (direct edits corrupt SOPS MAC verification).
   - NEVER decrypt secrets to stdout/logs (`sops -d`) into the conversation context.
   - Prefer `sops.templates` + systemd `LoadCredential` (`owner = "root"; mode = "0400";`) over world-readable files or interpolating secrets into `/nix/store`.
   - Always follow least-privilege host scoping in `.sops.yaml` (`common.yaml`, `workstation.yaml`, `k3s.yaml`, `secrets/server/{infra,monitoring,apps}.yaml`).
2. **No Unsolicited Live Mutations**:
   - NEVER run `nh os switch`, `nixos-rebuild switch`, `deploy` / `dep`, `kubectl apply/delete`, or `flux reconcile` unless the user explicitly asks you to apply/deploy now.
   - Default to read-only verification (`nix eval`, `nixos-rebuild dry-build`, `nix fmt`, security scan scripts) and hand back exact apply commands.
3. **Formatting**:
   - `nix fmt` runs `treefmt` (`deadnix --edit`, `nixfmt`, `taplo`, `gofmt`, `shfmt -i 2 -s -w`). Always format modified Nix/TOML/Go/shell files before finishing.

## Output Quality & Working Style

- **Check Before Proposing**: Before adding a service, port, `.arpa` hostname, Postgres DB, or Redis DB, inspect existing allocations (use the `add-server-service` skill's port checker).
- **State Scope & Blast Radius**: Explicitly name which host(s) (`desktop`, `laptop`, `server`, `compute`, `k3s-agent`) and layers (NixOS, Home Manager, K3s/Flux, SOPS, Docs) a change affects.
- **Verify Every Non-Trivial Change**: Run evaluation checks on all affected hosts (use the `nixos-change-verify` skill) and report concrete verification results — never claim a Nix change evaluates cleanly without testing it.
- **Keep Docs in Sync**: When adding/removing hosts, services, ports, `.arpa` routes, or SOPS keys, update the matching guide in `docs/` (`architecture.md`, `hosts.md`, `services.md`, `k3s.md`, `secrets.md`).
- **Use Workspace Skills & Specialists**:
  - `security-audit`: Run automated + deep security scans across NixOS, SOPS, systemd, firewall, K3s, and CI.
  - `nixos-change-verify`: Format, lint (`deadnix`/`nixfmt`), and pure-eval/dry-build affected hosts.
  - `add-server-service`: End-to-end bare-metal or K3s service scaffolding with port/DB conflict checking and hardening.
  - `tack-and-deploy`: Pin updates with `tack` and safe `deploy-rs`/`nh` rollouts.
  - `sops-secrets-ops`: Scoped SOPS secret creation, host onboarding, and key rotation.
  - `prompt-coach`: Refine vague prompts into high-signal specs and run self-critique quality checks.
  - `delegate-specialists`: Spin up specialized subagents from `.agents/agents/` (`security-auditor`, `nix-architect`, `k3s-ops`, `prompt-optimizer`) via `define_subagent` / `invoke_subagent` or parallel workflows.
