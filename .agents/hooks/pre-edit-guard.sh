#!/usr/bin/env bash
set -euo pipefail

# PreToolUse guard for write_file / edit_file:
# - Denies raw edits to SOPS-encrypted files under secrets/.
# - Denies writing plaintext private keys or Age secret keys.
# - Asks confirmation before editing machine-generated hardware-configuration.nix.

if ! command -v jq >/dev/null 2>&1; then
  echo '{}'
  exit 0
fi

payload="$(cat)"
path="$(printf '%s' "$payload" | jq -r '.toolCall.args.Path // empty')"

emit() {
  local decision="$1"
  local reason="$2"
  jq -n --arg d "$decision" --arg r "$reason" '{decision: $d, reason: $r}'
  exit 0
}

# 1. Block direct edits to secret files under secrets/ (allow docs/AGENTS.md)
if printf '%s' "$path" | grep -Eq '(^|/)secrets/.+\.(yaml|yml|json|env|key|pem)$'; then
  emit "deny" "Refusing direct edit to '$path'. SOPS-encrypted files under secrets/ must be modified with 'sops <file>' to preserve MAC integrity."
fi

# 2. Check written/replaced content for accidental plaintext secret material
content="$(printf '%s' "$payload" | jq -r '
  [
    .toolCall.args.Content // "",
    .toolCall.args.Replacement // "",
    ((.toolCall.args.Edits // []) | map(.Replacement // "") | join("\n"))
  ] | join("\n")
')"

if [[ $path != *"/.agents/"* ]] && printf '%s' "$content" | grep -Eq '(BEGIN (RSA |EC |OPENSSH |PGP |)PRIVATE KEY|AGE-SECRET-KEY-1[A-Z0-9]+|ghp_[A-Za-z0-9]{36}|github_pat_[A-Za-z0-9_]{20,}|AKIA[0-9A-Z]{16})'; then
  emit "deny" "Detected raw private key or API token material in edit content for '$path'. Store secrets in SOPS instead."
fi

# 3. Ask before modifying machine-generated hardware-configuration.nix
if printf '%s' "$path" | grep -Eq '(^|/)hardware-configuration\.nix$'; then
  emit "ask" "hardware-configuration.nix is machine-generated (managed via './install.sh refresh-hw' / 'save-hw'). Confirm manual edit?"
fi

echo '{"decision": "allow"}'
