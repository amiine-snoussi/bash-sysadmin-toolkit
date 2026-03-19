#!/usr/bin/env bash
set -euo pipefail

# ============================================================
# health-check.sh — System health report
# Reports disk, memory, CPU load, and service status.
# Usage: ./health-check.sh [--threshold 80] [--services "nginx,docker"]
# ============================================================

THRESHOLD=80
SERVICES="docker,ssh"
LOG_FILE="/tmp/health-check-$(date +%Y%m%d).log"

usage() {
  cat <<EOF
Usage: $(basename "$0") [OPTIONS]

System health check — reports disk, memory, CPU, services.

Options:
  -t, --threshold NUM   Disk/memory warning threshold (default: 80)
  -s, --services LIST   Comma-separated services to check (default: docker,ssh)
  -h, --help            Show this help
  -q, --quiet           Only show warnings

Examples:
  $(basename "$0")
  $(basename "$0") --threshold 90
  $(basename "$0") --services "nginx,docker,postgresql"
EOF
  exit 0
}

QUIET=false

while [[ $# -gt 0 ]]; do
  case "$1" in
    -t|--threshold) THRESHOLD="$2"; shift 2 ;;
    -s|--services) SERVICES="$2"; shift 2 ;;
    -q|--quiet) QUIET=true; shift ;;
    -h|--help) usage ;;
    *) echo "Unknown option: $1"; usage ;;
  esac
done

log() {
  local level="$1"; shift
  local msg="$*"
  local ts
  ts=$(date '+%Y-%m-%d %H:%M:%S')
  echo "[$ts] [$level] $msg" | tee -a "$LOG_FILE"
}

header() {
  if [[ "$QUIET" == false ]]; then
    echo ""
    echo "--- $1 ---"
  fi
}

WARNINGS=0

# --- Disk usage ---
header "Disk usage"
while IFS= read -r line; do
  usage_pct=$(echo "$line" | awk '{print int($5)}')
  mount=$(echo "$line" | awk '{print $6}')
  if (( usage_pct > THRESHOLD )); then
    log "WARN" "Disk $mount at ${usage_pct}% (threshold: ${THRESHOLD}%)"
    ((WARNINGS++))
  elif [[ "$QUIET" == false ]]; then
    log "OK" "Disk $mount at ${usage_pct}%"
  fi
done < <(df -h --output=pcent,target -x tmpfs -x devtmpfs 2>/dev/null | tail -n +2)

# --- Memory ---
header "Memory"
if command -v free &>/dev/null; then
  mem_total=$(free -m | awk '/^Mem:/ {print $2}')
  mem_used=$(free -m | awk '/^Mem:/ {print $3}')
  if (( mem_total > 0 )); then
    mem_pct=$(( mem_used * 100 / mem_total ))
    if (( mem_pct > THRESHOLD )); then
      log "WARN" "Memory at ${mem_pct}% (${mem_used}MB / ${mem_total}MB)"
      ((WARNINGS++))
    elif [[ "$QUIET" == false ]]; then
      log "OK" "Memory at ${mem_pct}% (${mem_used}MB / ${mem_total}MB)"
    fi
  fi

  swap_total=$(free -m | awk '/^Swap:/ {print $2}')
  swap_used=$(free -m | awk '/^Swap:/ {print $3}')
  if (( swap_total > 0 && swap_used > 0 )); then
    swap_pct=$(( swap_used * 100 / swap_total ))
    if (( swap_pct > 50 )); then
      log "WARN" "Swap usage at ${swap_pct}% — system may need more RAM"
      ((WARNINGS++))
    fi
  fi
fi

# --- CPU load ---
header "CPU load"
if [[ -f /proc/loadavg ]]; then
  load_1=$(awk '{print $1}' /proc/loadavg)
  cores=$(nproc 2>/dev/null || echo 1)
  # Compare using integer math (multiply by 100)
  load_100=$(echo "$load_1" | awk '{printf "%d", $1 * 100}')
  cores_100=$(( cores * 100 ))
  if (( load_100 > cores_100 )); then
    log "WARN" "CPU load ${load_1} exceeds core count (${cores} cores)"
    ((WARNINGS++))
  elif [[ "$QUIET" == false ]]; then
    log "OK" "CPU load ${load_1} (${cores} cores available)"
  fi
fi

# --- Top processes ---
if [[ "$QUIET" == false ]]; then
  header "Top 5 processes (by memory)"
  ps aux --sort=-%mem 2>/dev/null | head -6 | tee -a "$LOG_FILE"
fi

# --- Services ---
header "Service status"
IFS=',' read -ra SVC_LIST <<< "$SERVICES"
for svc in "${SVC_LIST[@]}"; do
  svc=$(echo "$svc" | xargs)  # trim whitespace
  if systemctl is-active --quiet "$svc" 2>/dev/null; then
    [[ "$QUIET" == false ]] && log "OK" "Service $svc: running"
  else
    log "WARN" "Service $svc: NOT running"
    ((WARNINGS++))
  fi
done

# --- Summary ---
echo ""
if (( WARNINGS > 0 )); then
  log "ALERT" "${WARNINGS} warning(s) found — review above"
  exit 1
else
  log "OK" "All checks passed"
  exit 0
fi