#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
cd "$REPO_ROOT"

DRY_BUILD=false
FORMAT_FIX=false
HOSTS=()

for arg in "$@"; do
  case "$arg" in
  --dry-build) DRY_BUILD=true ;;
  --fix) FORMAT_FIX=true ;;
  -h | --help)
    echo "Usage: $0 [--dry-build] [--fix] [host1 host2 ...]"
    echo "  If no hosts are passed, affected hosts are inferred from git status."
    exit 0
    ;;
  *) HOSTS+=("$arg") ;;
  esac
done

echo "=== 1. VCS & Untracked Flake Files Check ==="
untracked_nix=$(git ls-files --others --exclude-standard -- '*.nix' 2>/dev/null || true)
if [[ -n $untracked_nix ]]; then
  echo "[WARN] Untracked .nix files (Nix flakes will NOT see these until tracked with 'git add -N'):"
  printf '%s\n' "$untracked_nix" | sed 's/^/  /'
else
  echo "[OK] No untracked .nix files."
fi

echo
echo "=== 2. Format & Dead Code Check ==="
if [[ $FORMAT_FIX == true ]]; then
  nix fmt
else
  if command -v deadnix >/dev/null 2>&1; then
    deadnix --fail \
      --exclude hosts/desktop/hardware-configuration.nix \
      hosts/laptop/hardware-configuration.nix \
      hosts/server/hardware-configuration.nix \
      hosts/compute/hardware-configuration.nix \
      hosts/k3s-agent/hardware-configuration.nix \
      .tack || echo "[WARN] deadnix found unused bindings. Run 'nix fmt'."
  fi
  if command -v nixfmt >/dev/null 2>&1; then
    mapfile -t nix_files < <(git ls-files '*.nix' | grep -vE '(^|/)hardware-configuration\.nix$|^\.tack/')
    if [[ ${#nix_files[@]} -gt 0 ]]; then
      nixfmt --check "${nix_files[@]}" || echo "[WARN] nixfmt drift detected. Run 'nix fmt'."
    fi
  fi
  if command -v shfmt >/dev/null 2>&1; then
    mapfile -t sh_files < <(git ls-files '*.sh')
    if [[ ${#sh_files[@]} -gt 0 ]]; then
      shfmt -i 2 -s -d "${sh_files[@]}" || echo "[WARN] shfmt drift detected. Run 'nix fmt'."
    fi
  fi
fi

# Auto-detect impacted hosts if none specified
if [[ ${#HOSTS[@]} -eq 0 ]]; then
  changed=$(git status --porcelain | awk '{print $NF}')
  if [[ -z $changed ]]; then
    HOSTS=("desktop" "server")
  else
    declare -A host_set=()
    while IFS= read -r f; do
      case "$f" in
      flake.nix | .tack/* | modules/nixos/core/* | modules/nixos/services/* | pkgs/*)
        for h in desktop laptop server compute k3s-agent; do host_set["$h"]=1; done
        ;;
      modules/home/* | modules/nixos/desktop/* | modules/nixos/profiles/workstation.nix)
        host_set["desktop"]=1
        host_set["laptop"]=1
        ;;
      modules/nixos/profiles/server.nix)
        host_set["server"]=1
        host_set["compute"]=1
        host_set["k3s-agent"]=1
        ;;
      hosts/desktop/*) host_set["desktop"]=1 ;;
      hosts/laptop/*) host_set["laptop"]=1 ;;
      hosts/server/*) host_set["server"]=1 ;;
      hosts/compute/*) host_set["compute"]=1 ;;
      hosts/k3s-agent/*) host_set["k3s-agent"]=1 ;;
      esac
    done <<<"$changed"

    for h in desktop laptop server compute k3s-agent; do
      if [[ -n ${host_set[$h]:-} ]]; then
        HOSTS+=("$h")
      fi
    done

    if [[ ${#HOSTS[@]} -eq 0 ]]; then
      echo "[INFO] Changed files do not directly map to a NixOS host; skipping nix eval."
      exit 0
    fi
  fi
fi

echo
echo "=== 3. Pure Flake Evaluation (${HOSTS[*]}) ==="
for h in "${HOSTS[@]}"; do
  printf 'Evaluating nixosConfigurations.%s ... ' "$h"
  drv=$(nix eval ".#nixosConfigurations.${h}.config.system.build.toplevel.drvPath" --raw)
  printf 'OK (%s)\n' "$drv"
done

if [[ $DRY_BUILD == true ]]; then
  echo
  echo "=== 4. Dry-Build (${HOSTS[*]}) ==="
  for h in "${HOSTS[@]}"; do
    echo "--- dry-build: $h ---"
    nixos-rebuild dry-build --flake ".#${h}"
  done
fi

echo
echo "Verification complete. Next commands (run manually when ready):"
for h in "${HOSTS[@]}"; do
  case "$h" in
  desktop | laptop) echo "  nh os test . -H $h   # or: nh os switch . -H $h" ;;
  server | compute | k3s-agent) echo "  dep $h   # or: deploy .#$h" ;;
  esac
done
