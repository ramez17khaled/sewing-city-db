# Installation guide

This guide installs Sewing City **on your company's server**. It is written
for someone comfortable with a computer without necessarily being an IT
specialist: every command can be copied and pasted as it is.

Your company keeps full control: the data stays with you and your
administrator manages the employees' accounts. The software is **free** (MIT
license) and sends nothing to the project's authors.

**Contents**

1. [What you need](#1-what-you-need)
2. [Install Docker](#2-install-docker)
3. [Download Sewing City](#3-download-sewing-city)
4. [Configure (passwords)](#4-configure-passwords)
5. [Start and check](#5-start-and-check)
6. [HTTPS](#6-https)
7. [First sign-in](#7-first-sign-in)
8. [Backups and restore](#8-backups-and-restore)
9. [Upgrade](#9-upgrade)
10. [Install without Docker](#10-install-without-docker)
11. [Troubleshooting](#11-troubleshooting)
12. [Uninstall](#12-uninstall)

---

## 1. What you need

- **A server** that stays on during working hours: a small PC or a company
  server, or a rented server (VPS).
  - System: **Ubuntu 22.04 or 24.04** recommended (Debian or any other Linux
    distribution works). Windows and macOS are possible for a trial or a small
    business (see 2.2).
  - **2 GB of RAM**, **10 GB of disk**, Intel/AMD (x86-64) or ARM processor.
- A **network**: employees open the interface in their browser (computer,
  tablet or phone) by typing the server's address.
- About **30 minutes**.

Employees have **nothing to install**: a recent browser is enough (Chrome,
Firefox, Edge, Safari).

## 2. Install Docker

Docker runs the database and the interface in two ready-made "containers":
no need to install MySQL or Python yourself.

### 2.1 On Ubuntu / Debian (recommended)

Open a terminal on the server (or connect with SSH):

```bash
sudo apt update
```

```bash
sudo apt install -y docker.io docker-compose-v2 unzip openssl
```

Check:

```bash
sudo docker compose version
```

The command must print a version number (for example
`Docker Compose version v2.24`). In the rest of this guide, every `docker`
command starts with `sudo`.

### 2.2 On Windows or macOS

1. Install **Docker Desktop** from Docker's official website and start it.
2. On Windows, use **PowerShell** for the commands of this guide (without
   `sudo`). For step 4, open the `.env` file with Notepad.
3. The computer must stay on and Docker Desktop running for employees to
   reach the software.

## 3. Download Sewing City

1. On the project's GitHub page, open **Releases** (on the right) and
   download the `sewing-city-X.Y.Z.zip` file of the latest version (X.Y.Z is
   the version number).
2. Copy it to the server (USB key, `scp`, or a direct download with `wget` and
   the file's link), then:

```bash
cd /opt
```

```bash
sudo unzip ~/sewing-city-X.Y.Z.zip
```

```bash
cd /opt/sewing-city-X.Y.Z
```

The folder contains `docker-compose.yml`, `.env.example`, the guides, and the
SQL scripts (only needed for an installation without Docker).

## 4. Configure (passwords)

```bash
sudo cp .env.example .env
```

```bash
sudo chmod 600 .env
```

Generate a strong password (repeat for each value):

```bash
openssl rand -base64 24
```

Then open the file:

```bash
sudo nano .env
```

Replace **every** `change-me...` value (in nano: arrows to move, `Ctrl+O`
then `Enter` to save, `Ctrl+X` to quit):

| Variable | Value |
|---|---|
| `MYSQL_ROOT_PASSWORD` | a generated password (database administrator, used for backups) |
| `SC_APP_DB_PASSWORD` | another generated password (account of the web interface) |
| `SECRET_KEY` | another generated value, **32 characters minimum** (secures the sessions) |
| `SC_ADMIN_LOGIN` | the first administrator's login, in lowercase (e.g. `admin`, `k.haddad`) |
| `SC_ADMIN_PASSWORD` | their starting password: 10 characters minimum, at least one letter and one digit, must not contain the login |
| `SC_ADMIN_NAME` | their display name (e.g. `Karim Haddad`) |
| `SC_HTTP_PORT` | port of the interface, `8080` by default |
| `TZ` | time zone, `Asia/Beirut` by default |
| `SC_LOAD_SAMPLE_DATA` | `0` for real use, `1` for a trial with fictitious data |

`SC_IMAGE_REGISTRY` and `SC_VERSION` are already filled in the package: do not
change them (except `SC_VERSION` during an upgrade).

> Keep a copy of this file in a safe place (password manager): without
> `MYSQL_ROOT_PASSWORD` you can no longer restore a backup.
>
> For security, the interface **refuses to start** if an example value
> (`change-me...`) is left in `.env` or if `SECRET_KEY` is too short.

## 5. Start and check

```bash
sudo docker compose up -d
```

The first start downloads the images (a few minutes depending on the
connection) and creates the database. Check the status:

```bash
sudo docker compose ps
```

Wait until both lines (`db` and `web`) show **`healthy`** (1 to 2 minutes).
Then test the installation (replace the password):

```bash
sudo tests/smoke_test.sh http://localhost:8080 admin 'the-SC_ADMIN_PASSWORD-value'
```

The last line must be `All smoke tests passed.`

**Access from the other computers**: find the server's address with
`hostname -I` (for example `192.168.1.20`). Employees open
`http://192.168.1.20:8080`. If a firewall is active on the server:

```bash
sudo ufw allow 8080/tcp
```

The database is **never** exposed on the network: only the web interface can
reach it. The data lives in the Docker volume `sewing-city_db_data`; it
survives restarts and upgrades.

The containers restart automatically when the server restarts.

## 6. HTTPS

On a shared network or from the Internet, passwords must not travel in clear
text. Put a **reverse proxy** with a certificate in front of the interface.
The simplest is [Caddy](https://caddyserver.com/), which obtains and renews a
Let's Encrypt certificate by itself (you need a domain name pointing to the
server):

```bash
sudo apt install -y caddy
```

File `/etc/caddy/Caddyfile`:

```text
erp.your-company.com {
    reverse_proxy 127.0.0.1:8080
}
```

```bash
sudo systemctl reload caddy
```

Then in `.env`: `SC_HTTP_BIND=127.0.0.1`, `SC_COOKIE_SECURE=1`,
`SC_TRUST_PROXY=1`, and apply:

```bash
sudo docker compose up -d
```

Employees then use `https://erp.your-company.com`. On an internal network
without a public domain name, use a certificate from your internal
certificate authority with Caddy or nginx.

### Security checklist

Before giving the software to the employees:

- [ ] every `change-me` value of `.env` is replaced, the file is `chmod 600` and saved in a safe place;
- [ ] the interface is served over **HTTPS** (section 6) as soon as it leaves the local network;
- [ ] the database port (3306) is not open on the firewall (Docker does not publish it);
- [ ] the nightly backup is scheduled and copied to another machine (section 8);
- [ ] the first administrator changed their password and `SC_ADMIN_PASSWORD` is emptied in `.env`;
- [ ] each employee has their own account with the smallest role that is enough;
- [ ] the server receives the system's security updates (`sudo apt upgrade`) and Sewing City's (section 9).

What is protected and how: [SECURITY.md](../SECURITY.md).

## 7. First sign-in

1. Open the interface's address and sign in with `SC_ADMIN_LOGIN` and
   `SC_ADMIN_PASSWORD`.
2. Choose your personal password immediately.
3. You can then empty the `SC_ADMIN_PASSWORD=` line in `.env`: it is only used
   when **no** administrator exists.
4. Follow the **[user guide](USER_GUIDE.md)**: company details, employees,
   accounts, catalogue...

**Administrator password lost?** On the server:

```bash
sudo docker compose exec web python app.py reset-password admin
```

A temporary password is displayed; it must be changed at sign-in. To create
another administrator:

```bash
sudo docker compose exec web python app.py create-admin new.admin
```

## 8. Backups and restore

**Manual backup**:

```bash
sudo docker compose exec db /opt/sewing-city/scripts/backup.sh --keep 30
```

The file is created in the `backups/` folder next to `docker-compose.yml`
(`sewing_city-YYYYMMDD-HHMMSS.sql.gz`). `--keep 30` keeps the 30 most recent.
Backups contain personal data and password hashes: only the server's
administrator (`sudo`) can read them.

**Automatic backup every night at 2 am**:

```bash
sudo crontab -e
```

Add the line (adapt the folder):

```text
0 2 * * * cd /opt/sewing-city-X.Y.Z && docker compose exec -T db /opt/sewing-city/scripts/backup.sh --keep 30
```

**Regularly copy the `backups/` folder to another medium** (external disk,
another server, online storage): a backup kept on the same server does not
protect against a disk failure.

**Restore a backup** (replaces the current data):

```bash
gunzip -c backups/FILE-NAME.sql.gz | sudo docker compose exec -T db sh -c 'mysql -uroot -p"$MYSQL_ROOT_PASSWORD"'
```

## 9. Upgrade

First read the new version's notes (**Releases** page or `CHANGELOG.md`).

```bash
cd /opt/sewing-city-X.Y.Z
```

In `.env`, set `SC_VERSION=` to the new number, then:

```bash
sudo docker compose pull
```

```bash
sudo docker compose up -d
```

```bash
sudo docker compose exec db /opt/sewing-city/scripts/upgrade.sh
```

The script makes a backup, applies the database changes and keeps all the
data. The installed version is shown under your name in the interface. If
something goes wrong, put back the old `SC_VERSION` and restore the
`before-upgrade` backup from the `backups/` folder.

## 10. Install without Docker

For a server that already has MySQL **8.0.16 or later** (MariaDB is not
compatible) and Python **3.10 or later**:

```bash
# 1. Database (asks for MySQL's root password, then the web account's password)
scripts/install.sh --ask-app-password
```

```bash
# 2. Web interface
cd web
python3 -m venv .venv
. .venv/bin/activate
pip install -r requirements.txt
```

```bash
# 3. Start
export DB_USER=sc_web DB_PASSWORD='web-account-password' \
       SECRET_KEY="$(openssl rand -base64 32)" \
       SC_ADMIN_LOGIN=admin SC_ADMIN_PASSWORD='First-password-2026'
gunicorn --bind 127.0.0.1:5000 --workers 3 app:app
```

Run gunicorn as a systemd service and put nginx or Caddy in front of it
(HTTPS). Upgrades: `scripts/upgrade.sh`; backups: `scripts/backup.sh`. The
installer refuses to overwrite an existing database without `--force`.

## 11. Troubleshooting

| Problem | Solution |
|---|---|
| `docker compose up` reports a missing variable | fill it in `.env` |
| `db` stays `starting` | the first start takes 1 to 2 min; see `sudo docker compose logs db` |
| `SC_APP_DB_PASSWORD is required` in the `db` logs | set it in `.env`, then (first installation only, this erases the data) `sudo docker compose down -v` and `sudo docker compose up -d` |
| Nobody can sign in, `no administrator was created` in `sudo docker compose logs web` | `SC_ADMIN_PASSWORD` breaks the rules (10 characters, a letter, a digit, not containing the login): fix `.env` then `sudo docker compose up -d` |
| The sign-in page says "Server unavailable" | `sudo docker compose logs web` |
| `RuntimeError: SECRET_KEY ...` or `DB_PASSWORD ...` in `sudo docker compose logs web` | an example or too short value is left in `.env`: replace it (`openssl rand -base64 32`) then `sudo docker compose up -d` |
| The other computers cannot reach the interface | check the address (`hostname -I`), the port and the firewall (`sudo ufw allow 8080/tcp`) |
| "Missing or invalid CSRF token" | reload the page (the session expired) |
| "Account locked" | wait 15 minutes, or an administrator clicks **Unlock** |
| `.env` changed without effect | `sudo docker compose up -d` recreates the containers |

## 12. Uninstall

Stop the software and **keep** the data:

```bash
sudo docker compose down
```

Remove everything, **data included** (make a backup first!):

```bash
sudo docker compose down -v
```
