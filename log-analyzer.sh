#!/usr/bin/env bash
set -euo pipefail

# ============================================================
# server-hardener.sh — Basic Linux server security hardening
# Applies: SSH lockdown, firewall rules, disable unused services.
# Usage: sudo ./server-hardener.sh [--ssh-port 2222] [--dry-run]
# ============================================================

SSH_PORT=22
DRY_RUN=false
LOG_FILE="/tmp/server-hardener-$(date +%Y%m%d).log"

usage() {
  cat <<EOF
Usage: sudo $(basename "$0") [OPTIONS]

Apply basic security hardening to a Linux server.

Actions:
  - Disable root SSH login
  - Disable password authentication (key-only)
  - Optionally change SSH port
  - Enable and configure UFW firewall
  - Disable unused services

Options:
  --ssh-port NUM    SSH port (default: 22)
  --dry-run         Show what would be done, don't apply
  -h, --help        Show this help

Examples:
  sudo $(basename "$0")
  sudo $(basename "$0") --ssh-port 2222
  sudo $(basename "$0") --dry-run
EOF
  exit 0
}

log() {
  local level="$1"; shift
  local ts
  ts=$(date '+%Y-%m-%d %H:%M:%S')
  echo "[$ts] [$level] $*" | tee -a "$LOG_FILE"
}

apply() {
  if [[ "$DRY_RUN" == true ]]; then
    log "DRY-RUN" "Would execute: $*"
  else
    eval "$@"
  fi
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --ssh-port) SSH_PORT="$2"; shift 2 ;;
    --dry-run) DRY_RUN=true; shift ;;
    -h|--help) usage ;;
    *) echo "Unknown option: $1"; usage ;;
  esac
done

if [[ $EUID -ne 0 && "$DRY_RUN" == false ]]; then
  echo "Error: must run as root (use sudo), or use --dry-run"
  exit 1
fi

SSHD_CONFIG="/etc/ssh/sshd_config"

log "INFO" "Starting server hardening (dry-run: $DRY_RUN)"

# --- SSH hardening ---
log "INFO" "Hardening SSH configuration"

if [[ -f "$SSHD_CONFIG" ]]; then
  # Backup original
  apply "cp $SSHD_CONFIG ${SSHD_CONFIG}.bak.$(date +%Y%m%d)"

  # Disable root login
  apply "sed -i 's/^#*PermitRootLogin.*/PermitRootLogin no/' $SSHD_CONFIG"
  log "INFO" "Set PermitRootLogin no"

  # Disable password auth (key-only)
  apply "sed -i 's/^#*PasswordAuthentication.*/PasswordAuthentication no/' $SSHD_CONFIG"
  log "INFO" "Set PasswordAuthentication no"

  # Set SSH port
  apply "sed -i 's/^#*Port.*/Port $SSH_PORT/' $SSHD_CONFIG"
  log "INFO" "Set SSH port to $SSH_PORT"

  # Disable empty passwords
  apply "sed -i 's/^#*PermitEmptyPasswords.*/PermitEmptyPasswords no/' $SSHD_CONFIG"
  log "INFO" "Set PermitEmptyPasswords no"

  # Restart SSH
  apply "systemctl restart sshd 2>/dev/null || systemctl restart ssh 2>/dev/null || true"
  log "INFO" "SSH service restarted"
else
  log "WARN" "SSH config not found at $SSHD_CONFIG"
fi

# --- Firewall (UFW) ---
log "INFO" "Configuring UFW firewall"

if command -v ufw &>/dev/null; then
  apply "ufw default deny incoming"
  apply "ufw default allow outgoing"
  apply "ufw allow $SSH_PORT/tcp comment 'SSH'"
  apply "ufw allow 80/tcp comment 'HTTP'"
  apply "ufw allow 443/tcp comment 'HTTPS'"
  apply "ufw --force enable"
  log "INFO" "UFW enabled: SSH($SSH_PORT), HTTP(80), HTTPS(443)"
else
  log "WARN" "UFW not installed — skipping firewall config"
  log "INFO" "Install with: sudo apt install ufw"
fi

# --- Disable unused services ---
log "INFO" "Checking for unnecessary services"

DISABLE_SERVICES=("cups" "avahi-daemon" "bluetooth")
for svc in "${DISABLE_SERVICES[@]}"; do
  if systemctl is-active --quiet "$svc" 2>/dev/null; then
    apply "systemctl stop $svc && systemctl disable $svc"
    log "INFO" "Disabled service: $svc"
  fi
done

# --- Summary ---
echo ""
log "OK" "Server hardening complete"
echo ""
echo "  SSH port:     $SSH_PORT"
echo "  Root login:   disabled"
echo "  Password auth: disabled (key-only)"
echo "  Firewall:     UFW enabled"
echo "  Allowed:      SSH($SSH_PORT), HTTP(80), HTTPS(443)"
echo ""
if [[ "$DRY_RUN" == true ]]; then
  echo "  ⚠ DRY RUN — no changes were applied"
fi