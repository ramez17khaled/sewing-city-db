#!/usr/bin/env bash
# =============================================================================
#  SEWING CITY - scripts/install.sh
#  First installation on an existing MySQL 8 server (without Docker).
#
#  Usage:
#    scripts/install.sh                              # root@localhost, asks the password
#    scripts/install.sh -u admin -H 10.0.0.5 -P 3306
#    scripts/install.sh --ask-app-password           # also create the web app account
#                                                    (asks its password without showing it)
#    scripts/install.sh --sample                     # demo data (evaluation only)
#    scripts/install.sh --sample --test              # demo data + automated tests
#    scripts/install.sh --force                      # DROP an existing database first
#
#  An existing `sewing_city` database is never dropped without --force:
#  use scripts/upgrade.sh to update an installation and keep its data.
# =============================================================================
set -euo pipefail
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/lib.sh"

SAMPLE=0
RUN_TESTS=0
FORCE=0
APP_USER="${SC_APP_DB_USER:-sc_web}"
APP_PASSWORD="${SC_APP_DB_PASSWORD:-}"

usage() { sed -n '4,17p' "$0" | sed -E 's/^# ?//'; exit "${1:-0}"; }

while [[ $# -gt 0 ]]; do
    if common_option "$@"; then
        case "$1" in
            --sample)       SAMPLE=1 ;;
            --no-sample)    SAMPLE=0 ;;
            --test)         RUN_TESTS=1 ;;
            --force)        FORCE=1 ;;
            --app-user)     APP_USER="$2"; shift ;;
            --app-password) APP_PASSWORD="$2"; shift ;;   # visible in the shell history: prefer --ask-app-password
            --ask-app-password)
                read -r -s -p "Password for the web application account: " APP_PASSWORD; echo ;;
            -h|--help)      usage 0 ;;
            *) echo "Unknown option: $1" >&2; usage 1 ;;
        esac
        shift
    else
        shift "$?"
    fi
done

[[ $RUN_TESTS -eq 1 && $SAMPLE -eq 0 ]] && die "--test needs the demo data (add --sample)."
command -v mysql >/dev/null || die "mysql client not found."

ask_password
connection_args

if database_exists; then
    if [[ $FORCE -eq 0 ]]; then
        installed="$(sql_value "SELECT version FROM $DB_NAME.version_schema ORDER BY id_version DESC LIMIT 1" || true)"
        die "database '$DB_NAME' already exists (version ${installed:-unknown}).
       To update it and KEEP the data:   scripts/upgrade.sh
       To erase it and start again:      scripts/install.sh --force"
    fi
    info "--force: the existing database '$DB_NAME' will be DROPPED."
fi

info "Installing Sewing City $(product_version)"
for f in 00_create_database 01_schema 02_functions 03_triggers 04_views 05_procedures 06_seed_reference; do
    run_sql_file "$ROOT_DIR/sql/$f.sql"
done
[[ $SAMPLE -eq 1 ]] && run_sql_file "$ROOT_DIR/sql/07_sample_data.sql"
run_sql_file "$ROOT_DIR/sql/08_roles_security.sql"

# Every migration of this version is already part of the base scripts
for m in "$ROOT_DIR"/sql/migrations/[0-9]*.sql; do
    [[ -e "$m" ]] || continue
    "${MYSQL[@]}" -e "INSERT IGNORE INTO $DB_NAME.migration_appliquee (nom_fichier) VALUES ('$(basename "$m")')"
done

if [[ -n "$APP_PASSWORD" ]]; then
    info "Creating the web application account '$APP_USER'"
    "${MYSQL[@]}" <<SQL
CREATE USER IF NOT EXISTS '$(sql_quote "$APP_USER")'@'%' IDENTIFIED BY '$(sql_quote "$APP_PASSWORD")';
ALTER USER '$(sql_quote "$APP_USER")'@'%' IDENTIFIED BY '$(sql_quote "$APP_PASSWORD")';
GRANT sc_application TO '$(sql_quote "$APP_USER")'@'%';
SET DEFAULT ROLE sc_application TO '$(sql_quote "$APP_USER")'@'%';
SQL
fi

info "Database '$DB_NAME' installed."

if [[ $RUN_TESTS -eq 1 ]]; then
    info "Running tests"
    "${MYSQL[@]}" -t < "$ROOT_DIR/tests/test_sewing_city.sql"
fi
