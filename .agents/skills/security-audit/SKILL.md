---
name: security-audit
description: >-
  Run automated and deep security audits across SlopOS (NixOS hosts, SOPS secrets,
  systemd service hardening, firewall/port exposure, SSH/auth posture, K3s/Flux manifests,
  and CI workflows). Use when the user asks for a security scan, hardening review,
  secret-leak check, or pre-deploy security audit.
---

# SlopOS Security Audit

Use this skill to perform a structured, evidence-backed security review of the NixOS configuration, SOPS secret hygiene, K3s manifests, and CI workflows.

## Quick Automated Scan

Run the repository security scanner first:

```bash
bash .agents/skills/security-audit/scripts/scan.sh
```

To also run external scanners via `nix run` (when network access is available, e.g. `statix`, `gitleaks`, `shellcheck`, `kubeconform`):

```bash
bash .agents/skills/security-audit/scripts/scan.sh --deep
```

## Deep Multi-Agent Audit (Optional)

When the user asks for a thorough/deep audit or before major refactors, run the parallel workflow script using `run_workflow`:

- Script path: `.agents/workflows/deep-security-audit.py`
- Fans out 3 read-only review angles in parallel (`NixOS & Systemd Hardening`, `SOPS, Secrets & Auth`, `K3s, Networking & CI`) and aggregates prioritized findings.

## How to Report Findings

Classify every finding into one of these tiers and include clickable `file://` links with line numbers:

1. **Critical** — Active secret leaks, unencrypted files in `secrets/`, world-exposed unauthenticated admin panels, RCE/injection in CI workflows, privileged K8s containers without justification.
2. **High** — Missing auth on sensitive LAN services (e.g. backup restore UIs), SSH `PasswordAuthentication = true`, overly permissive PostgreSQL/ClickHouse/firewall rules, Nix store secret interpolation (`builtins.readFile` / raw password in `writeText`).
3. **Medium** — Custom `systemd.services.*` missing `ProtectSystem="strict"`, `NoNewPrivileges=true`, `PrivateTmp=true`, `ProtectHome=true`; K3s deployments using `:latest` images or missing `securityContext` / resource limits; unpinned GitHub Actions SHAs.
4. **Low / Homelab Tradeoff** — Intentional LAN-only ergonomics (e.g., `.arpa` HTTP+self-signed HTTPS routes, `PermitRootLogin = "prohibit-password"` for `deploy-rs` on servers). Call these out transparently as *accepted tradeoffs* rather than noise, and offer optional hardening if the user wants it.

## Follow-Up

After reporting findings, offer concrete, minimal Nix/YAML patches grouped by risk level — do not silently alter live auth or firewall rules without user confirmation.
