# Database migrations

Changes to **tables** (new column, new table, new index, data fix) for a new
version go here, so that companies can upgrade **without losing their data**.

- File name: `NNN_short_description.sql` (e.g. `001_add_product_size.sql`).
  Files are applied in name order by `scripts/upgrade.sh`, once each, and
  recorded in the `migration_appliquee` table.
- Start every file with `USE sewing_city;`.
- **Never edit a migration that was already released**: add a new one.
- Also update `sql/01_schema.sql` (or the seed) so that a **new** installation
  gets the same result: `scripts/install.sh` marks every migration as applied.
- Functions, triggers, views, procedures and roles do **not** need a migration:
  `scripts/upgrade.sh` re-creates them from `sql/02`, `03`, `04`, `05` and `08`.
- CI checks every pull request by installing the previous schema, running
  `scripts/upgrade.sh`, then the tests.
