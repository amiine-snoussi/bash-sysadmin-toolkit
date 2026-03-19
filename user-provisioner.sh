#!/usr/bin/env bash
set -euo pipefail

# ============================================================
# user-provisioner.sh — Create users with groups and SSH keys
# Automates: user creation, group assignment, SSH key setup,
# home directory permissions.
# Usage: ./user-provisioner.sh --user alice --group dev --key "ssh-ed25519 AAAA..."
# ============================================================

LOG_FILE="/tmp/user-provisioner-$(date +%Y%m%d).log"

usage() {
  cat <<EOF
Usage: $(basename "$0") [OPTIONS]

Create a system user with group membership and SSH key.

Options:
  -u, --user NAME       Username to create (required)
  -g, --group NAME      Primary group (created if missing)
  -k, --key "KEY"       SSH public key string
  -s, --shell PATH      Login shell (default: /bin/bash)
  -h, --help            Show this help

Examples:
  $(basename "$0") --user alice --group developers
  $(basename "$0") --user bob --group ops --key "ssh-ed25519 AAAA..."
  $(basename "$0") --user deploy --group deploy --shell /bin/bash
EOF
  exit 0
}

log() {
  local level="$1"; shift
  local ts
  ts=$(date '+%Y-%m-%d %H:%M:%S')
  echo "[$ts] [$level] $*" | tee -a "$LOG_FILE"
}

USERNAME=""
GROUP=""
SSH_KEY=""
SHELL_PATH="/bin/bash"

while [[ $# -gt 0 ]]; do
  case "$1" in
    -u|--user) USERNAME="$2"; shift 2 ;;
    -g|--group) GROUP="$2"; shift 2 ;;
    -k|--key) SSH_KEY="$2"; shift 2 ;;
    -s|--shell) SHELL_PATH="$2"; shift 2 ;;
    -h|--help) usage ;;
    *) echo "Unknown option: $1"; usage ;;
  esac
done

if [[ -z "$USERNAME" ]]; then
  echo "Error: --user is required"
  usage
fi

if [[ $EUID -ne 0 ]]; then
  echo "Error: must run as root (use sudo)"
  exit 1
fi

# --- Create group if it doesn't exist ---
if [[ -n "$GROUP" ]]; then
  if ! getent group "$GROUP" &>/dev/null; then
    groupadd "$GROUP"
    log "INFO" "Created group: $GROUP"
  else
    log "INFO" "Group already exists: $GROUP"
  fi
fi

# --- Create user ---
if id "$USERNAME" &>/dev/null; then
  log "WARN" "User already exists: $USERNAME"
else
  if [[ -n "$GROUP" ]]; then
    useradd -m -g "$GROUP" -s "$SHELL_PATH" "$USERNAME"
  else
    useradd -m -s "$SHELL_PATH" "$USERNAME"
  fi
  log "INFO" "Created user: $USERNAME (group: ${GROUP:-default}, shell: $SHELL_PATH)"
fi

# --- Set home directory permissions ---
HOME_DIR=$(eval echo "~$USERNAME")
chmod 750 "$HOME_DIR"
log "INFO" "Set $HOME_DIR permissions to 750"

# --- Setup SSH key ---
if [[ -n "$SSH_KEY" ]]; then
  SSH_DIR="$HOME_DIR/.ssh"
  AUTH_KEYS="$SSH_DIR/authorized_keys"

  mkdir -p "$SSH_DIR"
  chmod 700 "$SSH_DIR"

  if [[ -f "$AUTH_KEYS" ]] && grep -qF "$SSH_KEY" "$AUTH_KEYS"; then
    log "INFO" "SSH key already present for $USERNAME"
  else
    echo "$SSH_KEY" >> "$AUTH_KEYS"
    chmod 600 "$AUTH_KEYS"
    log "INFO" "Added SSH key for $USERNAME"
  fi

  chown -R "$USERNAME":"${GROUP:-$USERNAME}" "$SSH_DIR"
fi

# --- Summary ---
log "OK" "User $USERNAME provisioned successfully"
echo ""
echo "  User:  $USERNAME"
echo "  Group: ${GROUP:-$(id -gn "$USERNAME")}"
echo "  Home:  $HOME_DIR (750)"
echo "  Shell: $SHELL_PATH"
echo "  SSH:   ${SSH_KEY:+configured}${SSH_KEY:-not set}"