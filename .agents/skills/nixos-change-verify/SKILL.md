---
name: nixos-change-verify
description: >-
  Format, lint, and evaluate NixOS host configurations and custom packages before
  committing or deploying. Use after editing any .nix, .toml, .sh, or .tack file
  to verify flake evaluation, deadnix/nixfmt compliance, and VCS visibility.
---

# NixOS Change Verification

Run this verification workflow after making changes to `flake.nix`, `modules/`, `hosts/`, `pkgs/`, `scripts/`, or `.tack/`.

## Impact Mapping (Which Hosts to Verify)

| Changed Path | Hosts to Evaluate |
|---|---|
| `flake.nix`, `.tack/*`, `modules/nixos/core/*`, `modules/nixos/services/*` | All 5: `desktop laptop server compute k3s-agent` |
| `modules/home/*`, `modules/nixos/desktop/*`, `modules/nixos/profiles/workstation.nix` | `desktop laptop` |
| `modules/nixos/profiles/server.nix` | `server compute k3s-agent` |
| `hosts/<name>/*` | `<name>` |
| `pkgs/*` | Run `nix eval .#packages.x86_64-linux.<pkg>.drvPath` + affected hosts |

## Steps

1. **Run the verification helper**:
   ```bash
   # Auto-detects changed files and evaluates impacted hosts
   bash .agents/skills/nixos-change-verify/scripts/verify.sh

   # Or target specific host(s)
   bash .agents/skills/nixos-change-verify/scripts/verify.sh server compute

   # Include dry-build (checks derivation graph & substituters)
   bash .agents/skills/nixos-change-verify/scripts/verify.sh --dry-build server
   ```
2. **Watch for untracked `.nix` files**:
   - Flakes ignore untracked files in Git/JJ. If you created a new `.nix` file and get "file not found" during evaluation, track it with `git add -N <path>` (or let `jj` snapshot it) before re-evaluating.
3. **Format with `treefmt` / `nix fmt`** if formatting checks report drift:
   ```bash
   nix fmt
   ```
4. **Never auto-switch or auto-deploy**:
   - Report the exact verification output and provide the next apply command for the user:
     - Local workstation: `nh os test` (reverts on reboot) or `nh os switch`
     - Headless servers: `dep server` / `dep compute` / `dep k3s-agent` (or `deploy .#<host>`)
     - Disposable VM test: `./install.sh vm laptop`
