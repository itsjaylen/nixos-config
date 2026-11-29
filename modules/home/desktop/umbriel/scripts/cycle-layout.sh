# Cycle the active layout and notify which layout is now active.
umbriel msg workspace-set-layout toggle >/dev/null

scratchpad=$(umbriel focused-window --json 2>/dev/null | jq -r '.scratchpad // ""' || true)
if [ -n "$scratchpad" ]; then
  notify-send \
    -a "Umbriel" \
    -i "view-grid-symbolic" \
    -t 2000 \
    -h string:x-canonical-private-synchronous:umbriel-layout \
    "Scratchpad layout changed" \
    "Scratchpad: $scratchpad" || true
  exit 0
fi

IFS=$'\t' read -r name output layout < <(
  umbriel workspaces --json | jq -r '.[] | select(.focused) | "\(.name)\t\(.output)\t\(.layout)"' | head -n1
)

if [ -n "${layout:-}" ]; then
  notify-send \
    -a "Umbriel" \
    -i "view-grid-symbolic" \
    -t 2000 \
    -h string:x-canonical-private-synchronous:umbriel-layout \
    "Layout: ${layout^}" \
    "Workspace $name ($output)" || true
fi
