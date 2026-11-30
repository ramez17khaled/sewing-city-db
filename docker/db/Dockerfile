# Sewing City - MySQL 8 image with the database schema built in.
# Build from the repository root:  docker build -f docker/db/Dockerfile -t sewing-city-db .
FROM mysql:8.0

LABEL org.opencontainers.image.title="sewing-city-db" \
      org.opencontainers.image.description="Sewing City information system - MySQL 8 database" \
      org.opencontainers.image.licenses="MIT"

# Product files (used by the init scripts and by upgrade.sh / backup.sh)
COPY version.txt /opt/sewing-city/version.txt
COPY sql/        /opt/sewing-city/sql/
COPY scripts/    /opt/sewing-city/scripts/
COPY tests/      /opt/sewing-city/tests/

# First start only (empty data volume): files run in name order.
# .sh files must NOT be executable: the entrypoint then sources them, which
# gives them access to its docker_process_sql helper.
COPY sql/00_create_database.sql sql/01_schema.sql sql/02_functions.sql sql/03_triggers.sql \
     sql/04_views.sql sql/05_procedures.sql sql/06_seed_reference.sql sql/08_roles_security.sql \
     /docker-entrypoint-initdb.d/
COPY docker/db/initdb/ /docker-entrypoint-initdb.d/
COPY docker/db/conf/security.cnf /etc/mysql/conf.d/sewing-city-security.cnf

RUN chmod 644 /docker-entrypoint-initdb.d/* /etc/mysql/conf.d/sewing-city-security.cnf \
 && chmod 755 /opt/sewing-city/scripts/*.sh \
 && mkdir -p /opt/sewing-city/backups && chmod 700 /opt/sewing-city/backups

ENV SC_LOAD_SAMPLE_DATA=0 \
    SC_APP_DB_USER=sc_web

# Root may only connect from inside this container (no root@'%')
ENV MYSQL_ROOT_HOST=localhost

# Healthy only once the initialisation is finished (the application account is
# created last) and the real server listens on TCP. Uses the limited account,
# never root.
HEALTHCHECK --interval=10s --timeout=5s --start-period=120s --retries=10 \
  CMD MYSQL_PWD="$SC_APP_DB_PASSWORD" mysql -u"${SC_APP_DB_USER:-sc_web}" -h127.0.0.1 -N -e "SELECT 1 FROM sewing_city.version_schema LIMIT 1" || exit 1
