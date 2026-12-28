---
name: tack-and-deploy
description: >-
  Manage pinned flake/fetch inputs with Tack (.tack/pins.toml) and execute safe
  multi-host NixOS rollouts using nh, deploy-rs (`dep`), and Flux. Use when
  updating inputs, adding new flake inputs, troubleshooting builds/caches, or
  planning server deployments.
---

# Tack Pinning & Multi-Host Deployment

## Updating Inputs with Tack (Never `nix flake update`)

All inputs live in `.tack/pins.toml` and lock in `.tack/pins.lock.json`.

- **Preview available updates**: `tack look`
- **Update all inputs on LAN**: `tack update`
- **Update off-LAN** (skips LAN-only Gitea repos `ingestgo` & `fmm`):
  ```bash
  tack update --exclude=ingestgo,fmm
  ```
- **Update a single input**: `tack update <input-name>`
- **Adding a new binary-cached input**: Set `exclude_follow = ["nixpkgs"]` in `.tack/pins.toml` if the upstream repo maintains its own Cachix/Nyx cache (like `chaotic`, `umbriel`, `luciole`, `zen-browser`, `rex`, `winchain`) to avoid recompiling from source.

## Evaluating After Pin Updates

Always verify all impacted hosts before switching or deploying:

```bash
bash .agents/skills/nixos-change-verify/scripts/verify.sh desktop laptop server compute k3s-agent
```

## Safe Rollout Workflow

1. **Workstations (`desktop`, `laptop`)**:
   - Test safely (reverts on reboot): `nh os test`
   - Apply persistently: `nh os switch` (alias: `nr`)
   - Test `laptop` in QEMU VM first: `./install.sh vm laptop`
   - One-off remote builder bypass: `nh os switch -- --builders ""`
   - One-off LAN `ncps` cache bypass: `nh os switch -- --substituters "https://cache.nixos.org https://nix-community.cachix.org https://nix-gaming.cachix.org https://noctalia.cachix.org https://nyx-cache.chaotic.cx"`
2. **Headless Servers (`server`, `compute`, `k3s-agent`)**:
   - Uses `deploy-rs` over key-only `root` SSH with `autoRollback = true`, `magicRollback = true`, `confirmTimeout = 60`.
   - Roll out **canary-first** (`k3s-agent` -> `compute` -> `server`) rather than all at once when touching shared server/k3s/network modules:
     ```fish
     dep k3s-agent
     dep compute
     dep server
     ```
   - Only pass `--magic-rollback false` when intentionally changing SSH/network interfaces where rollback connectivity would trip.
3. **K3s Manifests (`manifests/`)**:
   - Push to `main` (Gitea), then check Flux status:
     ```fish
     flux get all -A
     flux reconcile source git flux-system
     flux reconcile kustomization flux-system
     ```
