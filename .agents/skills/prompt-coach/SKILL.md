---
name: prompt-coach
description: >-
  Help the user write sharper, higher-signal prompts for Antigravity (agy) on SlopOS
  and run a structured self-critique quality gate before returning complex plans or
  changes. Use when the user asks to improve a prompt, wants prompt templates,
  gives an underspecified request that needs scoping, or asks how to get better
  output from agy.
---

# Prompt Coach & Output Quality Gate

Use this skill in two modes:

## Mode 1: Helping the User Prompt Better

When the user asks how to prompt better, wants reusable prompts, or sends a very broad/ambiguous request:

1. Reference [Prompt Templates](./references/prompt-templates.md) for ready-to-use SlopOS templates.
2. Transform a vague request into a **5-part high-signal prompt**:
   - **Target**: Exact host(s) (`desktop`, `laptop`, `server`, `compute`, `k3s-agent`) or layer (`modules/nixos`, `modules/home`, `manifests`, `pkgs`).
   - **Outcome**: Concrete observable behavior (port, `.arpa` route, option name, package, or fixed symptom).
   - **Constraints**: Security/SOPS scope, bare-metal vs K3s, AirVPN confinement, no live switch/deploy, cache preservation (`exclude_follow`).
   - **Verification**: Exact command proving it works (`verify.sh`, `scan.sh`, `nix eval`, `dry-build`, QEMU VM).
   - **Mode / Slash Command**: Recommend the best Antigravity slash command when helpful:
     - `/plan` — Multi-file refactors or new architecture before touching files.
     - `/grill-me` — Interactive design interview to pin down tradeoffs before coding.
     - `/boost` — Deep thinking + multi-perspective verification for tricky debugging or security work.
     - `/compact` — Long session cleanup to keep output sharp and focused.
     - `/learn` — Persist a preference or correction after fixing a tricky issue.

## Mode 2: Agent Self-Critique Gate (Before Finalizing Complex Outputs)

Before replying on any non-trivial change or architectural proposal, silently verify:

1. **No Phantom Assumptions**: Did I actually read the target file(s) and check port/DB/option collisions?
2. **Host Isolation**: Did I avoid leaking workstation-only modules/packages onto headless servers (or vice versa)?
3. **Security First**: Are secrets scoped via `.sops.yaml` + `LoadCredential`, systemd units hardened, and K8s pods non-root?
4. **Tack & VCS**: Did I respect `.tack/pins.toml` (not `nix flake update`) and check that new `.nix` files are VCS-tracked?
5. **Real Verification**: Did I run `verify.sh` / `scan.sh` / `nix eval` instead of guessing, and clearly distinguish verified facts from manual next steps?
6. **Concise & Actionable**: Are all file references clickable `file://` links, and are next commands copy-pasteable in Fish syntax?
