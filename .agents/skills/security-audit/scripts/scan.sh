#!/usr/bin/env bash
set -euo pipefail

# SlopOS Security Scanner
# Audits SOPS integrity, secret leaks, SSH/auth posture, firewall exposure,
# systemd hardening, K3s manifests, Nix anti-patterns, and CI workflows.

REPO_ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
cd "$REPO_ROOT"

DEEP=false
for arg in "$@"; do
  case "$arg" in
  --deep) DEEP=true ;;
  -h | --help)
    echo "Usage: $0 [--deep]"
    echo "  --deep  Also invoke external tools (statix, gitleaks, shellcheck) if installed or via nix run"
    exit 0
    ;;
  esac
done

CRIT=0
HIGH=0
MED=0
INFO=0

section() {
  printf '\n=== %s ===\n' "$1"
}

crit() {
  CRIT=$((CRIT + 1))
  printf '[CRITICAL] %s\n' "$1"
}

high() {
  HIGH=$((HIGH + 1))
  printf '[HIGH]     %s\n' "$1"
}

med() {
  MED=$((MED + 1))
  printf '[MEDIUM]   %s\n' "$1"
}

info() {
  INFO=$((INFO + 1))
  printf '[INFO]     %s\n' "$1"
}

# 1. SOPS Integrity & Unencrypted Secrets Check
section "1. SOPS Encryption & Secret Leak Scan"

if [[ -d secrets ]]; then
  sops_count=0
  while IFS= read -r -d '' f; do
    base="$(basename "$f")"
    if [[ $base == "AGENTS.md" || $base == "GEMINI.md" || $base == "README.md" ]]; then
      continue
    fi
    sops_count=$((sops_count + 1))
    if [[ $f != *.yaml && $f != *.yml && $f != *.json && $f != *.env ]]; then
      high "Non-standard file inside secrets/: $f"
    fi
    if ! rg -q '^sops:' "$f" || ! rg -q 'ENC\[AES256_GCM,' "$f"; then
      crit "File in secrets/ does not look SOPS-encrypted: $f"
    fi
  done < <(find secrets -type f -print0)
  info "Verified SOPS metadata across ${sops_count} secret file(s) in secrets/"
fi

# Scan repo (excluding secrets/, .git, .jj, .tack/pins.lock.json, .agents/) for raw key material or tokens
SECRET_EXCLUDES=(
  --glob '!.git/**'
  --glob '!.jj/**'
  --glob '!secrets/**'
  --glob '!.tack/pins.lock.json'
  --glob '!.agents/**'
  --glob '!result'
  --glob '!result-*'
)

if hits=$(rg -n "${SECRET_EXCLUDES[@]}" \
  '(BEGIN (RSA |EC |OPENSSH |PGP |)PRIVATE KEY|AGE-SECRET-KEY-1[A-Z0-9]+|ghp_[A-Za-z0-9]{36}|github_pat_[A-Za-z0-9_]{20,}|AKIA[0-9A-Z]{16}|xox[baprs]-[A-Za-z0-9-]{10,})' . 2>/dev/null); then
  while IFS= read -r line; do
    crit "Potential plaintext secret material: $line"
  done <<<"$hits"
else
  info "No high-confidence private keys or cloud/GitHub tokens found in plaintext."
fi

# Check for Nix store secret interpolation hazards (builtins.readFile pointing at secrets or plaintext passwords)
if hits=$(rg -n --glob '*.nix' 'builtins\.readFile.*secret' . 2>/dev/null); then
  while IFS= read -r line; do
    crit "Possible Nix store secret leak via builtins.readFile: $line"
  done <<<"$hits"
fi

# 2. SSH & Authentication Posture
section "2. SSH & Authentication Posture"

if hits=$(rg -n --glob '*.nix' 'PasswordAuthentication\s*=\s*(lib\.mkDefault\s+)?true' modules hosts 2>/dev/null); then
  while IFS= read -r line; do
    high "SSH PasswordAuthentication enabled (check host overrides): $line"
  done <<<"$hits"
fi

if hits=$(rg -n --glob '*.nix' 'PermitRootLogin\s*=' modules hosts 2>/dev/null); then
  while IFS= read -r line; do
    info "SSH PermitRootLogin rule: $line"
  done <<<"$hits"
fi

if hits=$(rg -n --glob '*.nix' --glob '!hosts/server/services/data/{postgresql,redis,clickhouse}.nix' 'auth\.disabled\s*=\s*true|disableAuth\s*=\s*true|trust\b' hosts/server 2>/dev/null); then
  while IFS= read -r line; do
    high "Service with authentication disabled or trust auth: $line"
  done <<<"$hits"
fi

if hits=$(rg -n --glob '*.nix' --glob '!hosts/server/services/data/{postgresql,redis,clickhouse}.nix' '0\.0\.0\.0|listen_addresses.*\*' hosts/server modules/nixos 2>/dev/null); then
  while IFS= read -r line; do
    info "Wildcard bind address: $line"
  done <<<"$hits"
fi

# 3. Firewall & Exposed Ports Audit
section "3. Firewall & Exposed Ports"

if hits=$(rg -n --glob '*.nix' 'firewall\.enable\s*=\s*(lib\.mkForce\s+)?false' modules hosts 2>/dev/null); then
  while IFS= read -r line; do
    crit "Firewall explicitly disabled: $line"
  done <<<"$hits"
fi

if hits=$(rg -n --glob '*.nix' 'allowed(TCP|UDP)Port' modules hosts 2>/dev/null); then
  info "Declared firewall port openings:"
  printf '%s\n' "$hits" | sed 's/^/  /'
fi

# 4. Systemd Service Hardening Audit
section "4. Custom Systemd Service Hardening"

systemd_out="$(
  python3 - <<'PY'
import glob, re

files = sorted(glob.glob("hosts/**/*.nix", recursive=True) + glob.glob("modules/nixos/**/*.nix", recursive=True))
service_re = re.compile(r'systemd\.services\.([A-Za-z0-9_@.-]+)\s*=\s*\{')

for path in files:
    with open(path, "r", encoding="utf-8", errors="ignore") as fh:
        text = fh.read()
    for m in service_re.finditer(text):
        svc = m.group(1)
        start = m.start()
        line_no = text[:start].count("\n") + 1
        window = text[start : start + 3500]
        # Only audit custom long-running services defining ExecStart (skip upstream overrides & oneshots)
        if "serviceConfig" not in window or not re.search(r'\bExecStart\s*=', window):
            continue
        if re.search(r'Type\s*=\s*"oneshot"', window):
            continue
        required = ["ProtectSystem", "NoNewPrivileges", "PrivateTmp", "ProtectHome"]
        missing = [k for k in required if k not in window]
        if missing:
            print(f"{path}:{line_no} systemd.services.{svc} missing hardening: {', '.join(missing)}")
PY
)"
if [[ -n $systemd_out ]]; then
  while IFS= read -r line; do
    med "$line"
  done <<<"$systemd_out"
else
  info "All custom ExecStart systemd services include baseline hardening directives."
fi

# 5. K3s & Flux Manifest Security Audit
section "5. K3s & Flux Manifests"

if [[ -d manifests ]]; then
  # Exclude upstream Flux controller bundle from custom workload checks
  K8S_EXCLUDES=(--glob '!manifests/flux-system/gotk-components.yaml')

  if hits=$(rg -n "${K8S_EXCLUDES[@]}" '^\s*kind:\s*Secret\b' manifests 2>/dev/null); then
    while IFS= read -r line; do
      crit "Raw Kubernetes Secret found in Git manifests: $line"
    done <<<"$hits"
  else
    info "No raw Kubernetes Secret objects committed under manifests/."
  fi

  if hits=$(rg -n "${K8S_EXCLUDES[@]}" 'privileged:\s*true|hostNetwork:\s*true|hostPID:\s*true|hostIPC:\s*true' manifests 2>/dev/null); then
    while IFS= read -r line; do
      high "Elevated K8s pod privilege/host namespace: $line"
    done <<<"$hits"
  fi

  if hits=$(rg -n "${K8S_EXCLUDES[@]}" 'image:\s*\S+:latest\b' manifests 2>/dev/null); then
    while IFS= read -r line; do
      med "Unpinned :latest container image tag: $line"
    done <<<"$hits"
  fi

  if hits=$(rg -n "${K8S_EXCLUDES[@]}" 'value:\s*"\*"' manifests 2>/dev/null); then
    while IFS= read -r line; do
      med "Wildcard env value in manifest: $line"
    done <<<"$hits"
  fi

  if hits=$(rg -n "${K8S_EXCLUDES[@]}" 'runAsUser:\s*0\b|runAsNonRoot:\s*false' manifests 2>/dev/null); then
    while IFS= read -r line; do
      med "Container explicitly running as root: $line"
    done <<<"$hits"
  fi
fi

# 6. CI/CD Workflows & Nix Hygiene
section "6. CI Workflows & Nix Hygiene"

if [[ -d .github/workflows ]]; then
  if hits=$(rg -n 'uses:\s*[^@\s]+@(v[0-9]+|main|master)\b' .github/workflows 2>/dev/null); then
    while IFS= read -r line; do
      med "GitHub Action pinned to mutable ref instead of commit SHA: $line"
    done <<<"$hits"
  fi
  if hits=$(rg -n 'contents:\s*write' .github/workflows 2>/dev/null); then
    while IFS= read -r line; do
      info "Workflow requests contents: write: $line"
    done <<<"$hits"
  fi
fi

if hits=$(rg -n --glob '*.nix' 'allowInsecure|permittedInsecurePackages|trusted-users' modules hosts 2>/dev/null); then
  while IFS= read -r line; do
    info "Nix trust/insecurity setting (review scope): $line"
  done <<<"$hits"
fi

if command -v deadnix >/dev/null 2>&1; then
  if dead_out=$(deadnix --fail --exclude hosts/desktop/hardware-configuration.nix hosts/laptop/hardware-configuration.nix hosts/server/hardware-configuration.nix hosts/compute/hardware-configuration.nix hosts/k3s-agent/hardware-configuration.nix .tack 2>&1); then
    info "deadnix: no unused Nix bindings detected."
  else
    med "deadnix reported unused Nix code:"
    printf '%s\n' "$dead_out" | head -n 30 | sed 's/^/  /'
  fi
fi

# 7. Optional Deep External Scanners
if [[ $DEEP == true ]]; then
  section "7. Deep External Scanners"

  run_tool() {
    local bin="$1"
    shift
    if command -v "$bin" >/dev/null 2>&1; then
      info "Running $bin..."
      "$bin" "$@" || true
    else
      info "$bin not installed locally; trying nix run nixpkgs#$bin..."
      nix run "nixpkgs#$bin" -- "$@" || med "Could not run $bin via nix run (offline or sandboxed)."
    fi
  }

  run_tool statix check .
  run_tool gitleaks detect --source . --no-git --redact
  if [[ -d scripts ]]; then
    run_tool shellcheck install.sh scripts/*.sh
  fi
fi

section "Summary"
printf 'Critical: %d | High: %d | Medium: %d | Info: %d\n' "$CRIT" "$HIGH" "$MED" "$INFO"

if [[ $CRIT -gt 0 ]]; then
  exit 2
fi
