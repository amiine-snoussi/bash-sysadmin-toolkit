# bash-sysadmin-toolkit

Production-grade Bash scripts for Linux server administration. Every script uses `set -euo pipefail`, includes logging, error handling, `--help` flags, and argument parsing.

## Scripts

| Script | Purpose |
|--------|---------|
| `health-check.sh` | System health report: disk, memory, CPU load, service status. Configurable warning thresholds. |
| `user-provisioner.sh` | Create users with group assignment, SSH key setup, and home directory permissions. |
| `backup.sh` | Directory backup with date stamps and automatic rotation (keep last N copies). |
| `log-analyzer.sh` | Analyze nginx access logs: top IPs, status codes, error rate, top paths, 5xx details. |
| `server-hardener.sh` | Security hardening: SSH lockdown (no root, key-only), UFW firewall, disable unused services. Supports `--dry-run`. |

## Usage

```bash
# Health check with 90% warning threshold
./health-check.sh --threshold 90 --services "nginx,docker,postgresql"

# Create a user with SSH key
sudo ./user-provisioner.sh --user alice --group developers --key "ssh-ed25519 AAAA..."

# Backup with 14-day rotation
./backup.sh --source /var/www --dest /backups --keep 14

# Analyze nginx logs
./log-analyzer.sh --file /var/log/nginx/access.log --top 20

# Security hardening (preview first)
sudo ./server-hardener.sh --ssh-port 2222 --dry-run
sudo ./server-hardener.sh --ssh-port 2222
```

## Design principles

- Every script starts with `set -euo pipefail` for strict error handling
- All scripts log to `/tmp/` with timestamps and severity levels
- Arguments parsed with `--long-flags` and validated before execution
- `--help` on every script with usage examples
- Non-destructive by default: `server-hardener.sh` supports `--dry-run`

## Background

These scripts reflect real tasks I performed as server administrator for a multi-team development environment — managing user accounts, permissions, backups, and server security across 15 users and 3 teams.