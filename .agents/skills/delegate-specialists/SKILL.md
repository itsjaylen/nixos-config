---
name: delegate-specialists
description: >-
  Instantiate and invoke specialized SlopOS subagents (Security Auditor, Nix
  Architect, K3s/Flux Ops, Prompt Optimizer) using define_subagent and
  invoke_subagent, or run multi-agent parallel workflows. Use when a task
  benefits from isolated specialist review, parallel multi-angle analysis, or
  the user asks to run one of the repo's custom agents.
---

# SlopOS Specialist Agents

Reusable specialist agent blueprints live in `.agents/agents/`:

| Specialist | Blueprint File | Tools Mode | Best Used For |
|---|---|---|---|
| `slopos-security-auditor` | `.agents/agents/security-auditor.md` | Read-only (`EnableWriteTools: false`) | Secret leaks, SOPS scoping, systemd/K8s hardening, firewall & SSH posture, CI workflow security |
| `slopos-nix-architect` | `.agents/agents/nix-architect.md` | Read-only (or write if refactoring) | Flake/Tack hygiene, `custom.*` module design, workstation vs server eval isolation, `pkgs/` derivations |
| `slopos-k3s-ops` | `.agents/agents/k3s-ops.md` | Read-only (or write if editing manifests) | K3s/Flux manifests, Traefik `.arpa` routes, AdGuard DNS parity, Prometheus scrape & Homepage sync |
| `slopos-prompt-optimizer` | `.agents/agents/prompt-optimizer.md` | Read-only (`EnableWriteTools: false`) | Turning rough ideas into crisp SlopOS implementation specs and reviewing plans for missing edge cases |

## How to Invoke a Specialist Subagent

1. Read the blueprint file in `.agents/agents/<name>.md`.
2. Call `define_subagent` with:
   - `Name`: the specialist name (e.g., `slopos-security-auditor`)
   - `Description`: from the blueprint
   - `SystemPrompt`: the blueprint's system prompt body
   - `EnableWriteTools`: `false` for reviewers/auditors (default), `true` only when explicitly delegating edits
3. Call `invoke_subagent` with a concrete, scoped prompt specifying exact target files/hosts and the expected output format.
4. For multi-angle reviews, launch multiple specialists in parallel in the same turn (or run `.agents/workflows/deep-security-audit.py` via `run_workflow`).

## Parallel Audit Workflow

For a full automated multi-perspective security & configuration audit, invoke `run_workflow`:

- `ScriptPath`: `/home/jaylen/nixos-config/.agents/workflows/deep-security-audit.py`
- `Description`: `"Parallel SlopOS security, NixOS, and K3s audit"`
