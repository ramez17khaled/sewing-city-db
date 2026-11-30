#!/usr/bin/env bash
# =============================================================================
#  SEWING CITY - scripts/backup.sh
#  Full backup of the database (data, routines, triggers) in a .sql.gz file.
#
#  Usage:
#    scripts/backup.sh                      # into ./backups
#    scripts/backup.sh --keep 30            # and delete all but the 30 newest
#    BACKUP_DIR=/srv/backups scripts/backup.sh
#
#  With Docker:   docker compose exec db /opt/sewing-city/scripts/backup.sh
#                 (files go to the ./backups folder next to docker-compose.yml)
#  Restore:       gunzip -c FILE.sql.gz | mysql -u root -p
# =============================================================================
set -euo pipefail
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/lib.sh"

KEEP=0
LABEL=""
usage() { sed -n '4,15p' "$0" | sed -E 's/^# ?//'; exit "${1:-0}"; }

while [[ $# -gt 0 ]]; do
    if common_option "$@"; then
        case "$1" in
            --keep)  KEEP="$2"; shift ;;
            --label) LABEL="-$2"; shift ;;
            -h|--help) usage 0 ;;
            *) echo "Unknown option: $1" >&2; usage 1 ;;
        esac
        shift
    else
        shift "$?"
    fi
done

command -v mysqldump >/dev/null || die "mysqldump not found."
# Backups contain personal data and password hashes: owner-only files
umask 077
ask_password
connection_args

mkdir -p "$BACKUP_DIR"
chmod 700 "$BACKUP_DIR"
FILE="$BACKUP_DIR/${DB_NAME}-$(date +%Y%m%d-%H%M%S)${LABEL}.sql.gz"
info "Backup -> $FILE"
trap 'rm -f "$FILE"' ERR   # never leave a truncated backup behind
mysqldump "${CONN[@]}" --default-character-set=utf8mb4 --single-transaction --no-tablespaces \
    --routines --triggers --events --databases "$DB_NAME" | gzip > "$FILE"
trap - ERR
echo "  $(du -h "$FILE" | cut -f1) written"

if [[ "$KEEP" -gt 0 ]]; then
    # shellcheck disable=SC2012
    ls -1t "$BACKUP_DIR"/"${DB_NAME}"-*.sql.gz 2>/dev/null | tail -n +"$((KEEP + 1))" | xargs -r rm -f
fi
