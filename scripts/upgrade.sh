#!/usr/bin/env bash
# =============================================================================
#  SEWING CITY - scripts/upgrade.sh
#  Updates an existing installation to the version of these files, KEEPING
#  all the data.
#
#  Usage:
#    scripts/upgrade.sh                    # root@localhost, asks the password
#    scripts/upgrade.sh -u admin -H 10.0.0.5
#    scripts/upgrade.sh --no-backup        # skip the automatic backup
#
#  With Docker (after pulling the new images):
#    docker compose exec db /opt/sewing-city/scripts/upgrade.sh
#
#  Steps: 1. backup (mysqldump)  2. new migrations in sql/migrations
#         3. re-create functions, triggers, views, procedures, roles
#         4. record the new version
# =============================================================================
set -euo pipefail
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/lib.sh"

BACKUP=1
usage() { sed -n '4,17p' "$0" | sed -E 's/^# ?//'; exit "${1:-0}"; }

while [[ $# -gt 0 ]]; do
    if common_option "$@"; then
        case "$1" in
            --no-backup) BACKUP=0 ;;
            -h|--help)   usage 0 ;;
            *) echo "Unknown option: $1" >&2; usage 1 ;;
        esac
        shift
    else
        shift "$?"
    fi
done

command -v mysql >/dev/null || die "mysql client not found."
ask_password
connection_args

database_exists || die "database '$DB_NAME' not found. Use scripts/install.sh for a first installation."

CURRENT="$(sql_value "SELECT version FROM $DB_NAME.version_schema ORDER BY id_version DESC LIMIT 1")"
TARGET="$(product_version)"
info "Installed version: ${CURRENT:-unknown}  ->  new version: $TARGET"

if [[ $BACKUP -eq 1 ]]; then
    "$(dirname "$0")/backup.sh" -u "$DB_USER" -H "$DB_HOST" -P "$DB_PORT" \
        --label "before-upgrade-${CURRENT:-unknown}" || die "backup failed: upgrade cancelled (nothing was changed)"
fi

info "Applying migrations"
applied=0
for m in "$ROOT_DIR"/sql/migrations/[0-9]*.sql; do
    [[ -e "$m" ]] || continue
    name="$(basename "$m")"
    done_already="$(sql_value "SELECT 1 FROM $DB_NAME.migration_appliquee WHERE nom_fichier = '$name'")"
    [[ -n "$done_already" ]] && continue
    run_sql_file "$m"
    "${MYSQL[@]}" -e "INSERT INTO $DB_NAME.migration_appliquee (nom_fichier) VALUES ('$name')"
    applied=$((applied + 1))
done
echo "  $applied new migration(s)"

info "Re-creating functions, triggers, views, procedures and roles"
for f in 02_functions 03_triggers 04_views 05_procedures 08_roles_security; do
    run_sql_file "$ROOT_DIR/sql/$f.sql"
done

if [[ "$CURRENT" != "$TARGET" ]]; then
    "${MYSQL[@]}" -e "INSERT INTO $DB_NAME.version_schema (version, type_operation) VALUES ('$TARGET', 'UPGRADE')"
fi
info "Database '$DB_NAME' is now at version $TARGET."
