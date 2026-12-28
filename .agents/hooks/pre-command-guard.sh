#!/usr/bin/env bash
set -euo pipefail

# PreToolUse guard for run_command:
# - Denies `nix flake update` (SlopOS uses Tack), raw `sops -d`, and force-pushes to main.
# - Requires explicit confirmation (force_ask) before live NixOS switches or cluster deploys.

if ! command -v jq >/dev/null 2>&1; then
  echo '{}'
  exit 0
fi

payload="$(cat)"
cmd="$(printf '%s' "$payload" | jq -r '.toolCall.args.CommandLine // empty')"

if [[ -z $cmd ]]; then
  echo '{"decision": "allow"}'
  exit 0
fi

emit() {
  local decision="$1"
  local reason="$2"
  jq -n --arg d "$decision" --arg r "$reason" '{decision: $d, reason: $r}'
  exit 0
}

# 1. Block `nix flake update` (Tack manages pins)
if printf '%s' "$cmd" | grep -Eq '(^|[;&|[:space:]])nix[[:space:]]+flake[[:space:]]+update([[:space:]]|$)'; then
  emit "deny" "SlopOS pins all inputs via Tack (.tack/pins.toml). Run 'tack look' or 'tack update' instead of 'nix flake update'."
fi

# 2. Block direct SOPS decryption to stdout/agent context
if printf '%s' "$cmd" | grep -Eq '(^|[;&|[:space:]])sops[[:space:]]+.*(-d|--decrypt)([[:space:]]|$)'; then
  emit "deny" "Blocked 'sops --decrypt' to prevent plaintext secrets from leaking into agent context. Use 'sops <file>' interactively or audited scripts."
fi

# 3. Block force-pushing directly to main (Flux reconciles main live)
if printf '%s' "$cmd" | grep -Eq 'git[[:space:]]+push[[:space:]].*(--force|-f)([[:space:]]|$).*main'; then
  emit "deny" "Force-pushing to main is blocked because Flux CD continuously reconciles manifests/ from main."
fi

# 4. Require explicit user confirmation for live switches / remote deploys / K8s mutations
if printf '%s' "$cmd" | grep -Eq '(^|[;&|[:space:]])(nh[[:space:]]+os[[:space:]]+(switch|boot)|nixos-rebuild[[:space:]]+(switch|boot)|deploy([[:space:]]|$)|dep[[:space:]]+|kubectl[[:space:]]+(apply|delete|patch|edit|replace)|flux[[:space:]]+reconcile)'; then
  emit "force_ask" "This command mutates live NixOS or K3s cluster state. Please confirm before executing."
fi

echo '{"decision": "allow"}'
