# SlopOS Prompt Templates for Antigravity (`agy`)

Copy, tweak the `[brackets]`, and paste directly into `agy` for consistently sharp, verified output.

---

## 1. Add a New Self-Hosted Service
```text
Use the add-server-service skill to add [service-name] on [bare-metal server / K3s].
- Purpose: [what it does]
- Needs: [Postgres DB / Redis / SOPS secrets in secrets/server/apps.yaml / AirVPN confinement / none]
- Expose at: https://[name].arpa (LAN only) [or public via Cloudflare/Traefik]
- Constraints: Harden systemd/K8s securityContext, check port conflicts first, update AdGuard + lan-routes + homepage + docs/services.md.
- Verification: Run verify.sh server and security-audit scan.sh. Do NOT deploy yet.
```

## 2. Run a Security Audit & Fix Specific Findings
```text
Use the security-audit skill to scan the repo (run scan.sh and review systemd hardening, SOPS scopes, SSH/auth, firewall, K3s manifests, and CI workflows).
Group findings by Critical / High / Medium / Accepted Homelab Tradeoffs.
Propose minimal patches for High+ issues only, wait for my approval before editing auth or firewall rules.
```

## 3. Deep Multi-Agent Review (Before Big Merges or Refactors)
```text
Use the delegate-specialists skill (or run .agents/workflows/deep-security-audit.py) to review my current uncommitted changes from 3 angles in parallel:
1) NixOS/Flake/Tack correctness & host isolation
2) Security, SOPS, systemd, and firewall exposure
3) K3s/Flux/networking consistency
Return a single deduplicated action list with file links.
```

## 4. Debug a Broken Build, Evaluation, or Service
```text
Host: [desktop | laptop | server | compute | k3s-agent]
Symptom / exact error:
[paste error output]

Goal: Find the root cause (don't patch around symptoms), fix it cleanly following custom.* module conventions, verify with nixos-change-verify on all affected hosts, and explain why it broke.
```

## 5. Add or Update a Pinned Dependency (`tack`)
```text
Use the tack-and-deploy skill to [add / update] [input-name] in .tack/pins.toml.
- Note whether it needs exclude_follow = ["nixpkgs"] to keep binary cache hits.
- Wire it into [target module/host] without breaking headless server evaluation.
- Verify with nixos-change-verify across all affected hosts.
```

## 6. Refactor a NixOS or Home Manager Module
```text
/plan Refactor [path/to/module.nix] to [goal, e.g., expose typed custom.* options / split into submodules].
- Keep behavior 100% identical on [affected hosts].
- Check evaluation across all 5 hosts with verify.sh before finishing.
```

## 7. Quick Prompt Sharpening Rules
- **Name the host(s)** (`desktop`, `laptop`, `server`, `compute`, `k3s-agent`) so `agy` knows the profile and blast radius immediately.
- **Name the skill or deliverable** ("use `security-audit`", "verify with `verify.sh`", "do not switch/deploy").
- **Start big tasks with `/plan` or `/grill-me`** so design decisions are locked in before any file edits happen.
- **Run `/compact`** after finishing a big task before pivoting to an unrelated one.
