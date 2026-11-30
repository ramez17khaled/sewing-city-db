#!/bin/bash
# Sourced by the MySQL entrypoint on the first start (after 08_roles_security.sql).
# Creates the MySQL account used by the web interface, with the limited
# sc_application role (no DROP, no direct DELETE...).
if [ -z "${SC_APP_DB_PASSWORD:-}" ]; then
    mysql_error "SC_APP_DB_PASSWORD is required (password of the web application account)"
fi

sc_user="${SC_APP_DB_USER:-sc_web}"
sc_pass="${SC_APP_DB_PASSWORD//\\/\\\\}"
sc_pass="${sc_pass//\'/\'\'}"

mysql_note "Sewing City: creating the application account '${sc_user}'"
docker_process_sql <<SQL
CREATE USER IF NOT EXISTS '${sc_user}'@'%' IDENTIFIED BY '${sc_pass}';
GRANT sc_application TO '${sc_user}'@'%';
SET DEFAULT ROLE sc_application TO '${sc_user}'@'%';
SQL

# Mark every migration of this version as applied (they are part of the base scripts)
for m in /opt/sewing-city/sql/migrations/[0-9]*.sql; do
    [ -e "$m" ] || continue
    docker_process_sql <<SQL
INSERT IGNORE INTO sewing_city.migration_appliquee (nom_fichier) VALUES ('$(basename "$m")');
SQL
done
unset sc_pass
