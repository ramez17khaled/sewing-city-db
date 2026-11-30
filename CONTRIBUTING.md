# Contributing and releasing

## Development

```bash
docker compose up -d --build        # MySQL + web with demo data on http://localhost:5000
                                    # login: admin / Demo-2026-sewing
```

Without Docker, see the README (MySQL 8 + `scripts/install.sh --sample`).

Tests:

```bash
scripts/install.sh --sample --test --app-password dev-app-pw   # 100 SQL tests
cd web && pip install -r requirements-dev.txt
DB_USER=sc_web DB_PASSWORD=dev-app-pw python -m pytest          # web tests
```

## Versioning and releases (fully automatic)

There is nothing to do by hand: **every push to `main` that changes a crucial
file produces a new version**, once CI has passed.

**Crucial files** (`scripts/version.py`, `CRUCIAL_PREFIXES`): everything in
`sql/`, `web/` (except `web/tests/`), `docker/`, `scripts/`, `deploy/`, plus
`docker-compose.yml` and `version.txt`. Documentation (`*.md`), tests and the
CI configuration alone do not make a release.

**Which version number?** It is taken from `version.txt` and
`web/_version.py` (the higher of the two):

| Situation | New version |
|---|---|
| You raised `version.txt` or `web/_version.py` yourself (e.g. to `2.0.0`) | exactly that version |
| The version files still hold the last released version | automatic bump from the commit messages since the last release (table below) |
| No release exists yet | the version in `version.txt` (`1.0.0`) |
| The version files hold a number **lower** than the last release | the release fails with a clear message |

Automatic bump ([Conventional Commits](https://www.conventionalcommits.org/);
pull requests are squash-merged, so the **PR title** counts, and CI checks it):

| Commit message | Bump |
|---|---|
| `feat!: ...`, a `BREAKING CHANGE:` footer, or `[major]` | major `1.2.3 → 2.0.0` |
| `feat: ...` or `[minor]` | minor `1.2.3 → 1.3.0` |
| anything else (`fix:`, `security:`, `db:`, `refactor:`...) | patch `1.2.3 → 1.2.4` |

Examples: `feat: export invoices to PDF`, `fix(payment): accept EUR payments`,
`db: add a size column to produit`.

### What the Release workflow does

1. Waits for **CI** to succeed on `main` (lint, SQL tests, upgrade test, web
   tests, Docker build + smoke test).
2. `python3 scripts/version.py plan` decides whether to release and which
   version (see above).
3. Writes the version into `version.txt`, `web/_version.py` and
   `sql/06_seed_reference.sql`, adds the release notes to `CHANGELOG.md`
   (grouped: breaking changes, features, bug fixes...), commits
   `chore(release): vX.Y.Z [skip ci]`, tags `vX.Y.Z`, pushes both and creates
   the GitHub Release.
4. Builds and pushes `ghcr.io/<owner>/sewing-city-db` and
   `ghcr.io/<owner>/sewing-city-web` (amd64 + arm64) with the tags `X.Y.Z`,
   `X.Y`, `X` and `latest`, and attaches `sewing-city-X.Y.Z.zip` / `.tar.gz`
   (compose file, `.env.example` pre-filled with the right images, SQL,
   scripts, installation and user guides, changelog) and `SHA256SUMS.txt`.

**Manual run** (*Actions → Release → Run workflow*): force a `patch`, `minor`
or `major` release (tick *force* to release without a crucial change), or
publish an existing tag again.

**Try it locally** (changes nothing):

```bash
python3 scripts/version.py plan      # would a push release now, and which version?
python3 scripts/version.py current   # version that would be used
python3 scripts/version.py set 1.4.0 # write a version into the three files yourself
```

## Database changes

Changing a table? Add a migration in `sql/migrations/` (see the README there)
**and** update `sql/01_schema.sql`, so both new installations and upgrades get
the change. Functions, triggers, views and procedures are re-created by
`scripts/upgrade.sh`: just edit their files.

## One-time GitHub setup (repository owner)

1. **Settings → Actions → General → Workflow permissions**: select *Read and
   write permissions* (the Release workflow pushes the version commit and the
   tag).
2. Push to `main`: the first release is `v1.0.0` (from `version.txt`).
3. After the first release, open **your profile → Packages**, open
   `sewing-city-db` and `sewing-city-web` → **Package settings** →
   **Change visibility → Public**, so companies can pull the images without
   logging in.
4. Optional: **Settings → Branches**: protect `main` and require the CI checks.
   If direct pushes to `main` are blocked, the Release workflow cannot push its
   version commit: create a fine-grained personal access token with *Contents:
   read and write* on this repository and save it as the secret
   `RELEASE_TOKEN` (*Settings → Secrets and variables → Actions*), or allow
   GitHub Actions to bypass the rule.
