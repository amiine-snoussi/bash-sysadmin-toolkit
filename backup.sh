#!/usr/bin/env bash
set -euo pipefail

# ============================================================
# backup.sh — Directory backup with date stamp and rotation
# Keeps last N backups, removes older ones automatically.
# Usage: ./backup.sh --source /var/www --dest /backups --keep 7
# ============================================================

LOG_FILE="/tmp/backup-$(date +%Y%m%d).log"

usage() {
  cat <<EOF
Usage: $(basename "$0") [OPTIONS]

Backup a directory with timestamp and automatic rotation.

Options:
  -s, --source DIR    Directory to back up (required)
  -d, --dest DIR      Where to store backups (required)
  -k, --keep NUM      Number of backups to retain (default: 7)
  -h, --help          Show this help

Examples:
  $(basename "$0") --source /var/www --dest /backups
  $(basename "$0") --source /opt/app --dest /mnt/backup --keep 14
EOF
  exit 0
}

log() {
  local level="$1"; shift
  local ts
  ts=$(date '+%Y-%m-%d %H:%M:%S')
  echo "[$ts] [$level] $*" | tee -a "$LOG_FILE"
}

SOURCE=""
DEST=""
KEEP=7

while [[ $# -gt 0 ]]; do
  case "$1" in
    -s|--source) SOURCE="$2"; shift 2 ;;
    -d|--dest) DEST="$2"; shift 2 ;;
    -k|--keep) KEEP="$2"; shift 2 ;;
    -h|--help) usage ;;
    *) echo "Unknown option: $1"; usage ;;
  esac
done

if [[ -z "$SOURCE" || -z "$DEST" ]]; then
  echo "Error: --source and --dest are required"
  usage
fi

if [[ ! -d "$SOURCE" ]]; then
  log "ERROR" "Source directory does not exist: $SOURCE"
  exit 1
fi

mkdir -p "$DEST"

# --- Create backup ---
TIMESTAMP=$(date +%Y%m%d-%H%M%S)
BASENAME=$(basename "$SOURCE")
ARCHIVE="${DEST}/${BASENAME}-${TIMESTAMP}.tar.gz"

log "INFO" "Backing up $SOURCE → $ARCHIVE"

if tar -czf "$ARCHIVE" -C "$(dirname "$SOURCE")" "$BASENAME" 2>>"$LOG_FILE"; then
  SIZE=$(du -h "$ARCHIVE" | awk '{print $1}')
  log "OK" "Backup created: $ARCHIVE ($SIZE)"
else
  log "ERROR" "Backup failed for $SOURCE"
  exit 1
fi

# --- Rotate old backups ---
BACKUP_COUNT=$(find "$DEST" -name "${BASENAME}-*.tar.gz" -type f | wc -l)

if (( BACKUP_COUNT > KEEP )); then
  REMOVE_COUNT=$(( BACKUP_COUNT - KEEP ))
  log "INFO" "Rotating: removing $REMOVE_COUNT old backup(s) (keeping $KEEP)"

  find "$DEST" -name "${BASENAME}-*.tar.gz" -type f -printf '%T@ %p\n' \
    | sort -n \
    | head -n "$REMOVE_COUNT" \
    | awk '{print $2}' \
    | while IFS= read -r old_backup; do
        rm -f "$old_backup"
        log "INFO" "Removed old backup: $old_backup"
      done
fi

# --- Summary ---
REMAINING=$(find "$DEST" -name "${BASENAME}-*.tar.gz" -type f | wc -l)
log "OK" "Backup complete. $REMAINING backup(s) stored in $DEST"