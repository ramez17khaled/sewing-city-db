# Sewing City — free business management software (database + web interface)

![CI](../../actions/workflows/ci.yml/badge.svg)
![Release](../../actions/workflows/release.yml/badge.svg)

**Sewing City is a complete, free and open-source business database that
any company can install on its own server to manage its
business**: customers, product catalogue, orders, production, raw material
stock, suppliers, invoices, payments in multiple instalments and multiple
currencies, banking and payroll.

It was designed for **sewing, embroidery, curtain and upholstery workshops**,
and is suitable for any small or medium-sized business that **manufactures
and sells products to order**.

| | |
|---|---|
| **Price** | Free. No subscription, no licence to purchase, no user limit. |
| **Your data** | Remains on **your** server. Nothing is sent to the project authors. |
| **Your accounts** | Your administrator creates and manages your employees' accounts. |
| **Licence** | [MIT](LICENSE): use, modification and resale are permitted, including commercial use. |
| **Technologies** | MySQL 8, Python (Flask), Docker. Works without Internet access. |

> The data model comes from our final-year project (**BTS TS2
> Management Information Technology**, Bakhoun Technical Institute, 2020-2021, group
> project) for **Sewing City**, a workshop founded in 2006 in Halba (Akkar, Lebanon).
> The demonstration data is **fictional**.

---

## Table of contents

1. [What the software does](#1-what-the-software-does)
2. [Install in 5 steps](#2-install-in-5-steps)
3. [Daily use in 9 steps](#3-daily-use-in-9-steps)
4. [Back up and update](#4-back-up-and-update)
5. [Try before installing](#5-try-before-installing)
6. [Complete documentation](#6-complete-documentation)
7. [For developers](#7-for-developers)

---

## 1. What the software does

**For employees (web interface)**

- **Customers**: record with phone number, email and address (city, street).
- **Catalogue**: products classified by model, category, age group and
  colour, with their prices.
- **Orders**: multiple products per order with the customer's choices
  (size, embroidery...), workshop progress tracking: *Pending → In production →
  Ready → Delivered*.
- **Invoices**: in dollars or Lebanese pounds (using the daily exchange rate),
  **printed or saved as PDF** in 2 copies (customer and company).
- **Payments**: in a single payment or multiple instalments, in cash, by cheque,
  bank transfer or card, in the currency of choice.
- **Dashboard**: monthly revenue, unpaid invoices, cash on hand,
  orders in progress, stock alerts.
- **Employees (HR)**: employee records with department, role, salary and
  salary account; each employee sees **their own salary, transfers and work**
  in *My space*.
- **Purchasing**: suppliers, raw materials, supplier deliveries (which fill
  the stock), what is still owed to each supplier.
- **Production**: materials used and pieces made by each employee, with the
  stock checked automatically.
- **Bank & payroll**: deposit the cash at the bank, pay the monthly salaries
  in one click (never twice for the same month), pay suppliers.
- **Administration**: user accounts, company details, editable reference
  lists (categories, colours, banks, cities...), security log.
- **Audit log** (who did which money operation) and **database explorer**.

Everything is done in the web interface: **no SQL or coding skills needed**.

**Six roles**, each sees only what is relevant to them:

| Role | Example | Can do |
|---|---|---|
| Administrator | the manager | everything, + user accounts, company settings, reference lists |
| Management | a business partner | view everything, without modifying anything |
| Sales | the salesperson | customers, products, orders, invoices (and printing), payments |
| Accounting | the accountant | employee records, invoicing, payments, bank deposits, salaries, supplier payments, audit |
| Purchasing | the buyer | suppliers, raw materials, deliveries, stock |
| Production | the tailor | order progress, production recording, stock (without monetary amounts) |

Every role also has **My space**: their own salary, salary transfers, work done and account.

**Security**:

- encrypted passwords (scrypt), account locked after 5 failed attempts,
  mandatory password change at first login, session closed at logout and
  after 8 hours;
- business rules enforced by the database itself: a payment can never exceed
  the outstanding balance, a deposited payment or a bank transaction can no
  longer be modified;
- **least privilege**: the web interface connects to MySQL with an account
  that cannot pay salaries, deposit money, write directly into the tables or
  touch the logs;
- **tamper-proof logs**: every payment and every login is recorded with its
  real author, and can be neither modified nor deleted;
- hardened containers, database never exposed on the network, backups
  readable only by the administrator. Details: [SECURITY.md](SECURITY.md).

---

## 2. Install in 5 steps

You need a **server or computer running Linux** (Ubuntu recommended, 2 GB of
RAM) accessible to your employees on the company network. Detailed guide,
including Windows and installation without Docker:
**[docs/INSTALLATION.md](docs/INSTALLATION.md)**.

**Step 1 — Install Docker** (only once):

```bash
sudo apt update && sudo apt install -y docker.io docker-compose-v2 unzip openssl
```

**Step 2 — Download Sewing City**: from the **Releases** page of this GitHub
repository, download the latest `sewing-city-X.Y.Z.zip`, then:

```bash
unzip sewing-city-X.Y.Z.zip
cd sewing-city-X.Y.Z
```

**Step 3 — Choose your passwords**:

```bash
cp .env.example .env
chmod 600 .env
nano .env
```

Replace each `change-me` value (generate them with `openssl rand -base64 24`)
and choose the **first administrator** (`SC_ADMIN_LOGIN`,
`SC_ADMIN_PASSWORD`).

**Step 4 — Start**:

```bash
sudo docker compose up -d
```

Wait 1 to 2 minutes, then check that everything is `healthy`:

```bash
sudo docker compose ps
```

**Step 5 — Log in**: open `http://ADRESSE-DU-SERVEUR:8080` in a
browser, log in with the first administrator account and choose your
personal password.

> For access from the Internet or a shared network, put the interface
> behind **HTTPS** (5 lines of configuration, see
> [docs/INSTALLATION.md](docs/INSTALLATION.md#6-https)).

---

## 3. Daily use in 9 steps

Complete guide with special cases:
**[docs/USER_GUIDE.md](docs/USER_GUIDE.md)**.

1. **Configure the company** — *Administration → Company*: name and
   phone numbers (associated with invoices).
2. **Enter your employees** — *Employees → New employee*: department, role,
   salary and bank account (or cash).
3. **Create their accounts** — *Administration → New user*: one account per
   person, with their role, linked to their employee record. Write down the
   temporary password displayed and give it to the employee; they will change
   it at their first login, then find their salary and work in *My space*.
4. **Fill in the catalogue** — *Catalogue → New product*: name, model,
   category, age group, colour, price in dollars.
5. **Register a customer** — *Customers & suppliers → New customer*.
6. **Take an order** — *Orders → New order*: select the
   customer, add products, quantities and the customer's choices.
7. **Track workshop progress** — in the order: *Put into production*, then
   *Mark as ready* (and record the production: materials used, pieces per employee).
8. **Invoice** — in the order: choose the currency (and the exchange rate for
   Lebanese pounds), *Create invoice*, then *Print / PDF*. The order changes to *Delivered*.
9. **Collect payments** — in the invoice: *Record a payment*, as many times
   as the customer makes instalments, until it is *Paid*.

The **dashboard** then shows each day what remains to be collected, what
is in cash and which orders are in progress. Purchasing records supplier
deliveries (*Purchasing*), and Accounting deposits the cash and pays the
salaries and suppliers (*Bank & payroll*).

---

## 4. Back up and update

**Backup** (schedule every night, see the guide):

```bash
sudo docker compose exec db /opt/sewing-city/scripts/backup.sh --keep 30
```

**Update** to a new version (your data is preserved, a
backup is automatically created beforehand):

```bash
nano .env                               # SC_VERSION=<new version>
sudo docker compose pull
sudo docker compose up -d
sudo docker compose exec db /opt/sewing-city/scripts/upgrade.sh
```

Version numbers follow the *major.minor.patch* rule: `1.2.0 →
1.2.1` fixes bugs, `1.2 → 1.3` adds features, `1.x → 2.0` may
require a step described in the release notes.

---

## 5. Try before installing

With Docker installed, on any computer, **with demonstration
data**:

```bash
git clone https://github.com/<compte>/sewing-city-db.git
cd sewing-city-db
docker compose up -d --build
```

Open <http://localhost:5000> and log in with `admin` /
`Demo-2026-sewing` (the password will need to be changed). To delete everything:
`docker compose down -v`.

---

## 6. Complete documentation

| Document | For whom | Content |
|---|---|---|
| [docs/INSTALLATION.md](docs/INSTALLATION.md) | the IT manager | step-by-step installation (Linux, Windows, without Docker), HTTPS, backups, restoration, updates, troubleshooting |
| [docs/USER_GUIDE.md](docs/USER_GUIDE.md) | the administrator and employees | use of each screen, practical cases, advanced operations |
| [docs/database_design.md](docs/database_design.md) | developers | schema, conceptual/logical data models → tables, business rules |
| [SECURITY.md](SECURITY.md) | everyone | reporting a vulnerability, responsibilities, built-in security |
| [CONTRIBUTING.md](CONTRIBUTING.md) | developers | development, conventions, releasing versions |
| [CHANGELOG.md](CHANGELOG.md) | everyone | new features in each version (automatically generated) |

**Free, without warranty**: the software is provided as is (MIT licence).
The company installing it remains responsible for its server, its
backups and its accounts. Questions and suggestions are
welcome in the repository's *Issues*.

---

## 7. For developers

- **Database**: 39 tables, 25 triggers, 24 views, 29 stored procedures,
  8 functions, least-privilege MySQL roles ([sql/](sql/)).
- **Interface**: Flask + JavaScript without a framework ([web/](web/)).
- **Quality**: 100 SQL tests, 111 web tests (40+ of them for security and
  permissions), update test, end-to-end test of Docker images, on every push
  (GitHub Actions).
- **Automatic releases**: every push to `main` that changes a crucial file
  (SQL, application, Docker, scripts) makes a new version once CI passes. The
  number comes from `version.txt` / `web/_version.py` (raise it yourself, or
  let the workflow bump it from the commit messages: `fix:` → patch, `feat:` →
  minor, `feat!:` → major); the workflow updates the version files and the
  CHANGELOG, tags, creates the release and publishes the Docker images
  (amd64 + arm64) to GHCR. Details: [CONTRIBUTING.md](CONTRIBUTING.md).

```text
sql/            database (00 → 08), migrations/, example queries
scripts/        install.sh, upgrade.sh, backup.sh, version.py (automatic versioning)
web/            application (app.py, auth.py, entry.py, more.py), interface, invoice template, tests
docker/db/      database image         deploy/   docker-compose.yml + .env.example
tests/          SQL tests, smoke_test.sh            docs/     guides
```
