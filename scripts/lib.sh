#!/usr/bin/env bash
# Shared helpers for install.sh, upgrade.sh and backup.sh (sourced, not run).
# shellcheck disable=SC2034  # variables are used by the calling scripts

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DB_NAME="${DB_NAME:-sewing_city}"
DB_USER="${DB_USER:-root}"
DB_HOST="${DB_HOST:-localhost}"
DB_PORT="${DB_PORT:-3306}"
BACKUP_DIR="${BACKUP_DIR:-$ROOT_DIR/backups}"

# Inside the official MySQL container, reuse the root password it was started with
if [[ -z "${MYSQL_PWD:-}" && -n "${MYSQL_ROOT_PASSWORD:-}" ]]; then
    export MYSQL_PWD="$MYSQL_ROOT_PASSWORD"
fi

die()  { echo "ERROR: $*" >&2; exit 1; }
info() { echo "==> $*"; }

ask_password() {
    if [[ -z "${MYSQL_PWD+x}" ]]; then
        read -r -s -p "MySQL password for ${DB_USER}@${DB_HOST}: " MYSQL_PWD; echo
        export MYSQL_PWD
    fi
}

# Builds the mysql / mysqldump connection options
connection_args() {
    if [[ "$DB_HOST" == "localhost" ]]; then
        CONN=(-u "$DB_USER")
    else
        CONN=(--protocol=TCP -h "$DB_HOST" -P "$DB_PORT" -u "$DB_USER")
    fi
    MYSQL=(mysql "${CONN[@]}" --default-character-set=utf8mb4)
}

# Value of a single-column query (empty when no row)
sql_value() {
    "${MYSQL[@]}" -N -B -e "$1" 2>/dev/null | head -n 1
}

database_exists() {
    [[ -n "$(sql_value "SELECT SCHEMA_NAME FROM information_schema.SCHEMATA WHERE SCHEMA_NAME = '$DB_NAME'")" ]]
}

product_version() {
    tr -d '[:space:]' < "$ROOT_DIR/version.txt"
}

run_sql_file() {
    printf '  -> %-52s' "${1#"$ROOT_DIR"/}"
    "${MYSQL[@]}" < "$1"
    echo "OK"
}

# Escapes a value for a single-quoted SQL string
sql_quote() {
    local s=${1//\\/\\\\}
    printf "%s" "${s//\'/\'\'}"
}

common_option() {
    case "$1" in
        -u|--user) DB_USER="$2"; return 2 ;;
        -H|--host) DB_HOST="$2"; return 2 ;;
        -P|--port) DB_PORT="$2"; return 2 ;;
    esac
    return 0
}
