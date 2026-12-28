#!/usr/bin/env bash
set -euo pipefail

# SessionStart hook: injects concise live host & VCS context once per conversation.
if ! command -v jq >/dev/null 2>&1; then
  echo '{}'
  exit 0
fi

payload="$(cat)"
cwd="$(printf '%s' "$payload" | jq -r '.cwd // empty')"
if [[ -z $cwd || ! -d $cwd ]]; then
  cwd="$(cd .. && pwd)"
fi

host_name="$(hostname -s 2>/dev/null || echo unknown)"
vcs_summary=""
if [[ -d "$cwd/.git" ]]; then
  dirty_count="$(git -C "$cwd" status --porcelain 2>/dev/null | wc -l | tr -d ' ')"
  if [[ $dirty_count -gt 0 ]]; then
    preview="$(git -C "$cwd" status --porcelain 2>/dev/null | head -n 8 | tr '\n' '; ')"
    vcs_summary="Working tree has ${dirty_count} uncommitted item(s): ${preview}"
  else
    vcs_summary="Working tree is clean."
  fi
fi

msg="SlopOS session active on host '${host_name}'. ${vcs_summary} Workspace skills ready: security-audit, nixos-change-verify, add-server-service, tack-and-deploy, sops-secrets-ops, prompt-coach, delegate-specialists."

jq -n --arg msg "$msg" '{
  injectSteps: [
    {
      systemMessage: {
        systemMessage: $msg
      }
    }
  ]
}'
