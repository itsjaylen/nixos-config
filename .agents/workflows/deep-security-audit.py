"""
Parallel Deep Security & Configuration Audit Workflow for SlopOS.

Run with Antigravity's `run_workflow` tool:
  run_workflow(
      ScriptPath="/home/jaylen/nixos-config/.agents/workflows/deep-security-audit.py",
      Description="Parallel SlopOS security, NixOS, and K3s audit",
  )
"""

import json

phase("Automated Baseline Scan")
baseline = await agent(
    (
        "Run `bash .agents/skills/security-audit/scripts/scan.sh` via run_command and return "
        "its complete stdout output verbatim (do not modify any files)."
    ),
    schema={"type": "string"},
    role="Baseline Security Scanner",
    model="flash",
)
log("Baseline scan completed.")

ANGLES = [
    {
        "role": "NixOS & Systemd Security Reviewer",
        "prompt": (
            "Read `.agents/agents/security-auditor.md` and review `modules/nixos/` and `hosts/` "
            "for systemd hardening gaps, SSH/auth posture, firewall exposure, and Nix anti-patterns. "
            "Do NOT modify files. Use the baseline scanner output below to avoid repeating trivial info "
            "and focus on concrete High/Medium findings with exact `file:line` citations and minimal patches.\n\n"
            f"Baseline scan:\n{baseline}"
        ),
    },
    {
        "role": "SOPS, Secrets & CI Reviewer",
        "prompt": (
            "Read `.agents/agents/security-auditor.md` and audit `.sops.yaml`, `modules/nixos/core/sops.nix`, "
            "`scripts/`, and `.github/workflows/` for least-privilege SOPS scoping, secret handling "
            "(LoadCredential vs nix-store risks), and CI workflow security (unpinned actions, permissions, "
            "injection risks). NEVER run `sops -d` or print plaintext secrets. Do NOT modify files. "
            "Return concise findings with exact `file:line` citations.\n\n"
            f"Baseline scan:\n{baseline}"
        ),
    },
    {
        "role": "K3s, Flux & Routing Auditor",
        "prompt": (
            "Read `.agents/agents/k3s-ops.md` and audit `manifests/` (excluding `gotk-components.yaml`) "
            "and `hosts/server/services/infra/adguard.nix` for K8s pod securityContext, RBAC least-privilege, "
            "unpinned `:latest` images, raw Secrets, DNS/Traefik/Homepage parity, and port conflicts. "
            "Do NOT modify files. Return concise findings with exact `file:line` citations.\n\n"
            f"Baseline scan:\n{baseline}"
        ),
    },
]

phase("Parallel Specialist Reviews")


async def run_reviews(scope):
    results = await parallel(
        ANGLES,
        lambda item: agent(
            item["prompt"],
            schema={"type": "string"},
            role=item["role"],
        ),
    )
    log("Parallel tokens used:", json.dumps(tokens_used(scope)))
    return results


reviews = await with_budget(run_reviews, max_agents=5, max_seconds=420)

phase("Aggregate Report")
report = await agent(
    (
        "Synthesize the automated baseline scan and the 3 specialist reviews below into one clean, "
        "deduplicated SlopOS Security Audit Report grouped by:\n"
        "1. Critical\n2. High\n3. Medium\n4. Accepted Homelab Tradeoffs\n5. Top 5 Recommended Next Actions\n\n"
        "Preserve exact `file:line` citations and keep it crisp and actionable.\n\n"
        f"## Baseline Scan\n{baseline}\n\n"
        f"## NixOS & Systemd Review\n{reviews[0]}\n\n"
        f"## SOPS & CI Review\n{reviews[1]}\n\n"
        f"## K3s & Routing Review\n{reviews[2]}"
    ),
    schema={"type": "string"},
    role="Audit Report Synthesizer",
)

print(report)
