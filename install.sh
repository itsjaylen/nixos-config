#!/usr/bin/env bash
set -euo pipefail

# Colors for output
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m' # No Color

# Default values
MODE="switch"
TARGET_HOST=""
DO_PULL=false
REFRESH_HW=false
SAVE_HW=false

# Desktop root UUID used in placeholder hardware-configuration.nix copies
DESKTOP_ROOT_UUID="8e892293-6e3a-46fe-9d8f-7447fe848e22"

# Parse positional arguments
while [[ $# -gt 0 ]]; do
  case "$1" in
  update)
    MODE="switch"
    DO_PULL=true
    shift
    ;;
  save-hw)
    SAVE_HW=true
    shift
    ;;
  refresh-hw)
    REFRESH_HW=true
    shift
    ;;
  dry-build | dry)
    MODE="dry-build"
    shift
    ;;
  test)
    MODE="test"
    shift
    ;;
  boot)
    MODE="boot"
    shift
    ;;
  switch)
    MODE="switch"
    shift
    ;;
  vm)
    MODE="vm"
    shift
    ;;
  -h | --help)
    cat <<EOF
Usage: $0 [mode] [hostname]

Modes:
  switch       Build and switch (default)
  update       Safely pull latest Git changes (preserving local hardware-configuration.nix) and switch
  test         Build and activate without adding a boot entry
  boot         Build and set as next boot default
  dry | dry-build  Evaluate and show what would be built
  vm           Build a QEMU VM for the host
  refresh-hw   Regenerate hosts/<host>/hardware-configuration.nix from this machine
  save-hw      Commit hosts/<host>/hardware-configuration.nix to Git so future pulls stay clean
EOF
    exit 0
    ;;
  *)
    TARGET_HOST="$1"
    shift
    ;;
  esac
done

# Always run from repo root
cd "$(dirname "$0")"

# Fallback to system hostname if no host argument was provided
HOSTNAME="${TARGET_HOST:-$(hostname -s)}"
HOST_DIR="hosts/$HOSTNAME"
HW_FILE="$HOST_DIR/hardware-configuration.nix"

HW_BACKUP=""
HW_RESTORED=true
cleanup() {
  if [[ -n $HW_BACKUP && -f $HW_BACKUP ]]; then
    if [[ $HW_RESTORED == false ]]; then
      cp "$HW_BACKUP" "$HW_FILE"
      echo -e "${YELLOW}==> Restored local $HW_FILE after interrupted pull.${NC}"
    fi
    rm -f "$HW_BACKUP"
  fi
}
trap cleanup EXIT

generate_hw_config() {
  mkdir -p "$HOST_DIR"
  echo -e "${BLUE}==> Generating $HW_FILE from local hardware...${NC}"
  sudo nixos-generate-config --show-hardware-config >"$HW_FILE"
}

# Handle `save-hw`: commit this host's real hardware-configuration.nix into Git
if [[ $SAVE_HW == true ]]; then
  if [[ ! -d ".git" ]]; then
    echo -e "${RED}==> Error: Not a Git repository.${NC}"
    exit 1
  fi

  if [[ ! -f $HW_FILE ]] || { [[ $HOSTNAME != "desktop" ]] && grep -q "$DESKTOP_ROOT_UUID" "$HW_FILE"; }; then
    generate_hw_config
  fi

  git add "$HW_FILE"
  if git diff --cached --quiet -- "$HW_FILE"; then
    echo -e "${GREEN}==> $HW_FILE is already up to date in Git.${NC}"
  else
    git commit -m "chore($HOSTNAME): update hardware-configuration.nix" -- "$HW_FILE"
    echo -e "${GREEN}==> Committed $HW_FILE. Run 'git push' to share it with your repo.${NC}"
  fi
  exit 0
fi

# Perform a safe git pull if `update` was specified
if [[ $DO_PULL == true ]]; then
  if [[ ! -d ".git" ]]; then
    echo -e "${RED}==> Error: Not a Git repository, cannot pull updates.${NC}"
    exit 1
  fi

  # Protect local hardware-configuration.nix so `git pull` never fails or overwrites this host's disk UUIDs
  if [[ -f $HW_FILE ]] && ! git diff --quiet -- "$HW_FILE" 2>/dev/null; then
    echo -e "${YELLOW}==> Preserving local $HW_FILE across git pull...${NC}"
    HW_BACKUP="$(mktemp)"
    cp "$HW_FILE" "$HW_BACKUP"
    HW_RESTORED=false
    git checkout -- "$HW_FILE"
  elif [[ -f $HW_FILE ]] && ! git diff --cached --quiet -- "$HW_FILE" 2>/dev/null; then
    echo -e "${YELLOW}==> Preserving staged $HW_FILE across git pull...${NC}"
    HW_BACKUP="$(mktemp)"
    cp "$HW_FILE" "$HW_BACKUP"
    HW_RESTORED=false
    git reset HEAD -- "$HW_FILE" >/dev/null
    git checkout -- "$HW_FILE"
  fi

  echo -e "${BLUE}==> Pulling latest changes from Git (with autostash)...${NC}"
  git pull --rebase --autostash

  if [[ -n $HW_BACKUP && -f $HW_BACKUP ]]; then
    cp "$HW_BACKUP" "$HW_FILE"
    HW_RESTORED=true
    echo -e "${YELLOW}==> Restored local $HW_FILE (tip: run './install.sh save-hw' once to commit it and keep pulls spotless).${NC}"
  fi
fi

# Always ensure submodules are updated locally before Nix evaluates the flake
if [[ -d ".git" ]]; then
  echo -e "${BLUE}==> Updating Git submodules...${NC}"
  git submodule update --init --recursive
fi

# Ensure host directory exists
if [[ ! -d $HOST_DIR ]]; then
  echo -e "${BLUE}==> Creating missing host directory '$HOST_DIR'...${NC}"
  mkdir -p "$HOST_DIR"
fi

# Generate hardware-configuration.nix if requested, missing, or still holding desktop's placeholder UUIDs on another host
if [[ $REFRESH_HW == true ]]; then
  generate_hw_config
  exit 0
elif [[ ! -f $HW_FILE ]]; then
  generate_hw_config
elif [[ -z $TARGET_HOST && $HOSTNAME != "desktop" ]] && grep -q "$DESKTOP_ROOT_UUID" "$HW_FILE"; then
  echo -e "${YELLOW}==> Detected placeholder (desktop) UUIDs in $HW_FILE on host '$HOSTNAME'!${NC}"
  generate_hw_config
fi

# Only intent-to-add untracked files under this host's directory so Nix Flakes can see newly generated files
# without dirtying the Git index for everything else.
if [[ -d ".git" ]] && ! git ls-files --error-unmatch "$HW_FILE" >/dev/null 2>&1; then
  echo -e "${BLUE}==> Registering untracked $HW_FILE for Nix flake evaluation...${NC}"
  git add -N "$HW_FILE"
fi

echo -e "${BLUE}==> Preparing Nix flake (Mode: ${GREEN}$MODE${BLUE}, Host: ${GREEN}$HOSTNAME${BLUE})...${NC}"

# Execute mode logic
if [[ $MODE == "vm" ]]; then
  echo -e "${BLUE}==> Building QEMU VM for '$HOSTNAME'...${NC}"
  nixos-rebuild build-vm --flake ".#$HOSTNAME" --accept-flake-config
  echo -e "${GREEN}==> VM build complete! Run with: ./result/bin/run-$HOSTNAME-vm${NC}"
elif command -v nh >/dev/null 2>&1; then
  if [[ $MODE == "dry-build" ]]; then
    echo -e "${BLUE}==> Running nh os build --dry for '$HOSTNAME'...${NC}"
    nh os build . -H "$HOSTNAME" --dry -- --accept-flake-config
  else
    echo -e "${BLUE}==> Running nh os $MODE for '$HOSTNAME'...${NC}"
    nh os "$MODE" . -H "$HOSTNAME" -- --accept-flake-config
  fi
  echo -e "${GREEN}==> Operation '$MODE' for '$HOSTNAME' completed successfully!${NC}"
else
  echo -e "${BLUE}==> Running nixos-rebuild $MODE for '$HOSTNAME'...${NC}"
  sudo nixos-rebuild "$MODE" --flake ".#$HOSTNAME" --accept-flake-config
  echo -e "${GREEN}==> Operation '$MODE' for '$HOSTNAME' completed successfully!${NC}"
fi
