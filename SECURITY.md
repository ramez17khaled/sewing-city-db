# Security policy

## Reporting a vulnerability

Please **do not open a public issue**. Use GitHub's private
**Security → Report a vulnerability** form of this repository, with the
version, the steps to reproduce and the impact. You will get an answer within
7 days.

## Supported versions

Security fixes are released for the **latest minor version**. Follow the
releases and upgrade (`docs/INSTALLATION.md`, section 9).

## Responsibilities of the company that installs it

Sewing City runs on each company's own servers. The company is responsible for:

- strong, unique values in `.env`, a file kept private (`chmod 600`);
- serving the interface over **HTTPS** (`docs/INSTALLATION.md`, section 6);
- one account per employee, the smallest role that is enough, and
  deactivating the accounts of people who leave;
- nightly backups copied to another machine, and system updates of the server.

## Security model

### Database (MySQL)

| Account / role | Can do | Cannot do |
|---|---|---|
| `sc_owner@localhost` | owns every function, procedure, trigger and view (their `DEFINER`); data rights on `sewing_city` only | **log in** (`ACCOUNT LOCK`), touch other databases, change the schema |
| `sc_web` (role `sc_application`) — the web interface | read the data; write business data **only through 27 stored procedures** that enforce the business rules; manage its own user accounts and security log (insert only) | write any table directly, change or purge the logs, run the procedures it does not use, `DROP`/`CREATE`, read other databases |
| `sc_lecture`, `sc_vente`, `sc_achat`, `sc_comptable` | read business tables and views (table by table) + their department's writes | read **password hashes** (`utilisateur`) or the security log (`journal_connexion`) |
| `sc_production` | four views and the production tables | money, personal data |
| `root` | administration | connect from outside the database container (`MYSQL_ROOT_HOST=localhost`) |

- **Who may run which operation** (salaries, bank deposits, supplier
  payments, employee records: Accounting / Admin only) is checked by the web
  application for every request; the database adds the business rules (a
  salary is never paid twice for the same month, a deposited payment is
  locked...) and the audit log records every money operation with its author.
- **Business rules in the database**: 25 triggers and the procedures enforce
  the rules whatever the client (web interface, MySQL console, another tool):
  no payment above the balance, no change to a deposited payment, no deleted
  bank transaction, enough stock before production...
- **Tamper-proof logs**: `journal_audit` (every payment and bank transaction)
  and `journal_connexion` (logins, failures, account changes) refuse every
  `UPDATE`, and refuse `DELETE` of entries younger than 365 days.
- **Attribution that cannot be faked**: each audit entry stores the real MySQL
  session user (`USER()`), plus the web login when it comes from the
  interface: `r.khoury (sc_web@172.18.0.3)`.
- **Server settings** (`docker/db/conf/security.cnf`): `local_infile=OFF`,
  `skip_name_resolve`, `max_connect_errors`; the database port is not
  published by Docker.
- **Upgrades** re-apply the grants and remove the broader grants of earlier
  versions.

### Web interface

- Passwords hashed with **scrypt**; minimum 10 characters, a letter and a
  digit, not containing the login; temporary passwords must be changed at the
  first login.
- **5 failed logins** lock the account for 15 minutes; per-IP throttling;
  the same answer for an unknown login and a wrong password (constant time).
- **Sessions**: signed `HttpOnly`, `SameSite=Lax` cookies (`Secure` behind
  HTTPS); **absolute lifetime** (`SC_SESSION_HOURS`, 8 h by default);
  **logout invalidates the session server-side** (a copied cookie stops
  working); deactivating an account or changing its role or password closes
  its sessions immediately.
- **CSRF token** on every state-changing request; role checked on the server
  for every API call.
- **Refuses to start** with a missing, example (`change-me`) or short
  (< 32 characters) `SECRET_KEY`, or an example database password.
- **Headers**: strict Content-Security-Policy (no third-party script, the
  libraries are bundled), `X-Frame-Options: DENY`, `nosniff`,
  `Referrer-Policy`, `Permissions-Policy`, `Cross-Origin-Opener-Policy`,
  HSTS when served over HTTPS, `no-store` on pages and API.
- **Containers**: the web container runs as a non-root user, with a read-only
  file system, no Linux capabilities and `no-new-privileges`.
- **Optional TLS** to a MySQL server on another machine (`DB_SSL_CA`).

### Backups

`scripts/backup.sh` writes owner-only files (`umask 077`, folder `700`): they
contain personal data and password hashes. `scripts/upgrade.sh` always backs
up first and stops if the backup fails.

### Tested

The CI runs 30+ security tests on every push: definers and grants
(`tests/test_sewing_city.sql`), what the web account is refused, sessions,
secrets and headers (`web/tests/test_security.py`), permissions of each role
(`web/tests/test_permissions.py`).

## Known limits

- Single sign-on (LDAP / Active Directory / OIDC) and two-factor
  authentication are not available.
- Secrets are passed as environment variables (visible to whoever controls
  Docker on the server); Docker secrets are not used yet.
- Users with the **Management**, **Accounting** or **Administrator** role
  can see employees' salaries and bank account numbers (Employees tab,
  database explorer). Other employees only see their own salary, with the
  account number masked, in *My space*.
