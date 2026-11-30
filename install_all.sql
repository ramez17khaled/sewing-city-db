-- =============================================================================
--  SEWING CITY - install_all.sql
--  DEVELOPMENT ONLY - one-file install WITH demo data from the mysql client
--  (companies use scripts/install.sh or Docker, see docs/INSTALLATION.md),
--  started from the project folder:
--
--      cd sewing-city-db
--      mysql -u root -p --default-character-set=utf8mb4
--      mysql> SOURCE install_all.sql;
--
--  (SOURCE is a mysql client command: it does not work in MySQL Workbench.
--   In Workbench, open and run the files of sql/ in order 00 -> 08.)
-- =============================================================================

SOURCE sql/00_create_database.sql;
SOURCE sql/01_schema.sql;
SOURCE sql/02_functions.sql;
SOURCE sql/03_triggers.sql;
SOURCE sql/04_views.sql;
SOURCE sql/05_procedures.sql;
SOURCE sql/06_seed_reference.sql;
SOURCE sql/07_sample_data.sql;
SOURCE sql/08_roles_security.sql;
