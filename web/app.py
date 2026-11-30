"""
Sewing City - web interface for the `sewing_city` MySQL database.

Production:  gunicorn --bind 0.0.0.0:5000 app:app      (see web/Dockerfile)
Development: FLASK_DEBUG=1 SECRET_KEY=dev python app.py

Command line (accounts are managed by the company that installs the product):
    python app.py create-admin <login>      create an administrator (asks the password)
    python app.py reset-password <login>    set a new temporary password

Configuration: see .env.example at the root of the project.
"""
import argparse
import datetime
import decimal
import getpass
import os
import secrets
import sys

import pymysql
from flask import Flask, g, jsonify, request, send_from_directory
from flask.json.provider import DefaultJSONProvider
from werkzeug.middleware.proxy_fix import ProxyFix

import auth
import entry
import more
from auth import require
from db import close_db, one, query
from _version import __version__

PAGE_SIZE = 25
# Tables never shown in the database explorer (password hashes, security log)
HIDDEN_TABLES = {"utilisateur", "journal_connexion"}


class JSONProvider(DefaultJSONProvider):
    """Serialise DECIMAL and DATE values coming from MySQL."""

    @staticmethod
    def default(o):
        if isinstance(o, decimal.Decimal):
            return float(o)
        if isinstance(o, (datetime.date, datetime.datetime)):
            return o.isoformat()
        if isinstance(o, bytes):
            return o.decode("utf-8", "replace")
        return DefaultJSONProvider.default(o)


PLACEHOLDER = "change-me"   # values of .env.example that must be replaced


def check_secret(name, value, min_length=0):
    """Refuses to start with a missing, example or too short secret."""
    if not value:
        raise RuntimeError(f"{name} environment variable is required (see .env.example)")
    if PLACEHOLDER in value.lower():
        raise RuntimeError(f"{name} still has the example value from .env.example: replace it")
    if len(value) < min_length:
        raise RuntimeError(f"{name} is too short ({len(value)} characters, at least {min_length}): "
                           "generate one with  openssl rand -base64 32")
    return value


def _secret_key():
    key = os.environ.get("SECRET_KEY")
    if not key and os.environ.get("FLASK_DEBUG") == "1":
        print("WARNING: SECRET_KEY not set, using a random development key", file=sys.stderr)
        return secrets.token_hex(32)
    check_secret("SECRET_KEY", key, min_length=32)
    db_password = os.environ.get("DB_PASSWORD", "")
    if db_password and PLACEHOLDER in db_password.lower():
        raise RuntimeError("DB_PASSWORD still has the example value from .env.example: replace it")
    return key


def create_app():
    app = Flask(__name__, static_folder="static", static_url_path="/static")
    app.json = JSONProvider(app)
    app.config.update(
        SECRET_KEY=_secret_key(),
        SESSION_COOKIE_NAME="sc_session",
        SESSION_COOKIE_HTTPONLY=True,
        SESSION_COOKIE_SAMESITE="Lax",
        SESSION_COOKIE_SECURE=os.environ.get("SC_COOKIE_SECURE", "0") == "1",
        PERMANENT_SESSION_LIFETIME=datetime.timedelta(hours=int(os.environ.get("SC_SESSION_HOURS", "8"))),
        MAX_CONTENT_LENGTH=1024 * 1024,
    )
    if os.environ.get("SC_TRUST_PROXY", "0") == "1":
        # behind a reverse proxy (nginx, Caddy, Traefik) doing HTTPS
        app.wsgi_app = ProxyFix(app.wsgi_app, x_for=1, x_proto=1, x_host=1)
    app.teardown_appcontext(close_db)
    app.register_blueprint(auth.bp)
    app.register_blueprint(entry.bp)
    app.register_blueprint(more.bp)
    return app


app = create_app()


@app.after_request
def security_headers(resp):
    resp.headers["X-Content-Type-Options"] = "nosniff"
    resp.headers["X-Frame-Options"] = "DENY"
    resp.headers["Referrer-Policy"] = "same-origin"
    resp.headers["Content-Security-Policy"] = (
        "default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline'; "
        "img-src 'self' data:; connect-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'self'"
    )
    resp.headers["Permissions-Policy"] = "camera=(), microphone=(), geolocation=(), payment=(), usb=()"
    resp.headers["Cross-Origin-Opener-Policy"] = "same-origin"
    resp.headers["Cross-Origin-Resource-Policy"] = "same-origin"
    if app.config["SESSION_COOKIE_SECURE"]:
        # served over HTTPS: browsers must never use plain HTTP for this site again
        resp.headers["Strict-Transport-Security"] = "max-age=31536000; includeSubDomains"
    if request.path.startswith("/api/") or request.path in ("/", "/login"):
        resp.headers["Cache-Control"] = "no-store"
    return resp


@app.errorhandler(pymysql.MySQLError)
def mysql_error(err):
    code = err.args[0] if err.args else 0
    message = err.args[1] if len(err.args) > 1 else str(err)
    # 1644 = SIGNAL from a trigger / procedure, 3819 = CHECK, 1452/1062 = FK / UNIQUE
    # Inside the procedures (run by the limited sc_owner account) MySQL reports a
    # broken foreign key without details (1216/1217): explain it to the user.
    if code in (1216, 1217, 1451, 1452):
        return jsonify(error="Invalid reference: a selected item does not exist or is not of the right type "
                             "(customer, product, supplier...), or it is still in use.", code=code), 400
    # 1264/1292/1366/1406/3140 = out of range, bad date, bad value, too long, invalid JSON
    if code in (1644, 3819, 1062, 1048, 1264, 1265, 1292, 1366, 1406, 3140):
        return jsonify(error=message, code=code), 400
    app.logger.exception("MySQL error")
    return jsonify(error="Database error", code=code), 500


# ---------------------------------------------------------------------------
# Pages & health
# ---------------------------------------------------------------------------
@app.get("/")
def index():
    return send_from_directory(app.static_folder, "index.html")


@app.get("/login")
def login_page():
    return send_from_directory(app.static_folder, "login.html")


@app.get("/health")
def health():
    """Used by Docker / load balancers. Does not reveal anything sensitive."""
    try:
        one("SELECT 1 AS ok")
        return jsonify(status="ok", version=__version__)
    except pymysql.MySQLError:
        return jsonify(status="database unavailable", version=__version__), 503


# ---------------------------------------------------------------------------
# Dashboard
# ---------------------------------------------------------------------------
@app.get("/api/summary")
@require("dashboard")
def summary():
    data = dict(
        clients=one("SELECT COUNT(*) AS n FROM client")["n"],
        employes=one("SELECT COUNT(*) AS n FROM employe WHERE actif")["n"],
        commandes_en_cours=one(
            "SELECT COUNT(*) AS n FROM commande WHERE statut IN ('EN_ATTENTE','EN_PRODUCTION','PRETE')"
        )["n"],
        alertes_stock=one("SELECT COUNT(*) AS n FROM v_stock_matiere WHERE a_commander")["n"],
        statuts_commandes=query(
            "SELECT statut, COUNT(*) AS n FROM commande GROUP BY statut ORDER BY FIELD(statut,"
            "'EN_ATTENTE','EN_PRODUCTION','PRETE','LIVREE','ANNULEE')"
        ),
    )
    # Money figures only for the roles that can see invoices
    if g.user["role"] in auth.PERMISSIONS["factures"]:
        data.update(
            factures_ouvertes=one(
                "SELECT COUNT(*) AS n FROM v_facture_situation WHERE statut_paiement <> 'PAYEE'"
            )["n"],
            reste_a_payer=query(
                "SELECT devise, SUM(reste) AS montant FROM v_facture_situation "
                "GROUP BY devise HAVING SUM(reste) > 0 ORDER BY devise DESC"
            ),
            caisse=query("SELECT devise, nb_paiements, montant FROM v_caisse_non_deposee ORDER BY devise DESC"),
            statuts_factures=query(
                "SELECT statut_paiement, COUNT(*) AS n FROM v_facture_situation GROUP BY statut_paiement"
            ),
        )
    return jsonify(data)


@app.get("/api/turnover")
@require("factures")
def turnover():
    return jsonify(query("SELECT * FROM v_chiffre_affaires_mensuel ORDER BY mois, devise"))


@app.get("/api/top-products")
@require("dashboard")
def top_products():
    return jsonify(query(
        "SELECT nom_prd, nom_catg, SUM(qte_vendue) AS qte FROM v_ventes_par_produit "
        "GROUP BY num_prd, nom_prd, nom_catg ORDER BY qte DESC LIMIT 8"
    ))


# ---------------------------------------------------------------------------
# Invoices & payments
# ---------------------------------------------------------------------------
@app.get("/api/invoices")
@require("factures")
def invoices():
    statut = request.args.get("statut")
    sql = "SELECT * FROM v_facture_situation"
    params = ()
    if statut in ("PAYEE", "PARTIELLE", "IMPAYEE"):
        sql += " WHERE statut_paiement = %s"
        params = (statut,)
    return jsonify(query(sql + " ORDER BY date_facture DESC, num_facture DESC", params))


@app.get("/api/invoices/<int:num>")
@require("factures")
def invoice_detail(num):
    head = one("SELECT * FROM v_facture_situation WHERE num_facture = %s", (num,))
    if not head:
        return jsonify(error="Invoice not found"), 404
    return jsonify(
        facture=head,
        lignes=query(
            "SELECT nom_prd, nom_mod, nom_coul, qte, prix_unitaire, montant_ligne, devise "
            "FROM v_facture_imprimable WHERE num_facture = %s", (num,)
        ),
        paiements=query(
            "SELECT * FROM v_paiement_detail WHERE num_facture = %s ORDER BY date_paie, num_paie", (num,)
        ),
    )


@app.post("/api/invoices/<int:num>/payments")
@require("paiement")
def add_payment(num):
    """Records a payment through sp_enregistrer_paiement: every rule of the
    database (balance, currency, dates...) is checked by the triggers.
    The audit log records the logged-in user (@app_user)."""
    data = request.get_json(silent=True) or {}
    taux = data.get("taux_change")
    query(
        "CALL sp_enregistrer_paiement(%s, %s, %s, %s, %s, %s, %s, %s, @num_paie)",
        (num, data.get("montant"), data.get("devise"), taux if taux not in ("", None) else None,
         data.get("mode"), data.get("num_emp"), data.get("date") or None, data.get("description") or None),
    )
    return jsonify(ok=True, facture=one("SELECT * FROM v_facture_situation WHERE num_facture = %s", (num,))), 201


@app.get("/api/employees")
@require("paiement")
def employees():
    """Employees who can receive a payment (no salary information)."""
    return jsonify(query(
        "SELECT num_emp, nom_complet, nom_dept, actif FROM v_employe "
        "WHERE nom_dept IN ('Sales', 'Accounting') ORDER BY nom_dept DESC, nom_complet"
    ))


@app.get("/api/currencies")
@require("dashboard")
def currencies():
    return jsonify(query("SELECT id_arg, code_arg, desc_arg FROM argent ORDER BY id_arg"))


# ---------------------------------------------------------------------------
# Orders, clients, suppliers
# ---------------------------------------------------------------------------
@app.get("/api/orders")
@require("commandes")
def orders():
    return jsonify(query("SELECT * FROM v_commande_resume ORDER BY date_cmd DESC, num_cmd DESC"))


@app.get("/api/orders/<int:num>")
@require("commandes")
def order_detail(num):
    head = one(
        "SELECT c.num_cmd, c.date_cmd, c.statut, c.remarque, c.num_client, c.num_frs, "
        "       fn_nom_complet(c.num_client) AS client, f.raison_sociale AS fournisseur, "
        "       (SELECT MIN(num_facture) FROM facture WHERE num_cmd = c.num_cmd) AS num_facture "
        "FROM commande c LEFT JOIN fournisseur f ON f.num_frs = c.num_frs WHERE c.num_cmd = %s", (num,))
    if not head:
        return jsonify(error="Order not found"), 404
    return jsonify(
        commande=head,
        lignes=query("SELECT * FROM v_commande_detail WHERE num_cmd = %s", (num,)),
        production=query("SELECT * FROM v_production_detail WHERE num_cmd = %s ORDER BY date_prod", (num,)),
    )


@app.get("/api/clients")
@require("tiers")
def clients():
    return jsonify(query("SELECT * FROM v_solde_client ORDER BY reste_a_payer DESC, client"))


@app.get("/api/suppliers")
@require("tiers")
def suppliers():
    return jsonify(query("SELECT * FROM v_solde_fournisseur ORDER BY raison_sociale, devise"))


# ---------------------------------------------------------------------------
# Stock & production
# ---------------------------------------------------------------------------
@app.get("/api/stock")
@require("stock")
def stock():
    return jsonify(query("SELECT * FROM v_stock_matiere ORDER BY nom_mat"))


@app.get("/api/production")
@require("stock")
def production():
    return jsonify(
        productivite=query(
            "SELECT * FROM v_productivite_employe WHERE pieces_produites > 0 ORDER BY pieces_produites DESC"
        ),
        productions=query("SELECT * FROM v_production_detail ORDER BY date_prod DESC, num_prod DESC"),
    )


# ---------------------------------------------------------------------------
# Bank & payroll
# ---------------------------------------------------------------------------
@app.get("/api/bank")
@require("banque")
def bank():
    return jsonify(
        soldes=query("SELECT * FROM v_solde_banque ORDER BY nom_bq, devise"),
        transactions=query("SELECT * FROM v_transaction_detail ORDER BY date_trans DESC, num_trans DESC"),
        salaires=query(
            "SELECT mois, devise, COUNT(*) AS nb, SUM(montant) AS total FROM v_salaires_payes "
            "GROUP BY mois, devise ORDER BY mois, devise"
        ),
    )


@app.get("/api/audit")
@require("audit")
def audit():
    return jsonify(query(
        "SELECT id_audit, date_action, nom_table, operation, cle, utilisateur, anciennes, nouvelles "
        "FROM journal_audit ORDER BY id_audit DESC LIMIT 100"
    ))


# ---------------------------------------------------------------------------
# Schema explorer & data browser
# ---------------------------------------------------------------------------
def object_names():
    rows = query(
        "SELECT table_name AS name, table_type AS type FROM information_schema.tables "
        "WHERE table_schema = DATABASE()"
    )
    return {r["name"]: r["type"] for r in rows if r["name"] not in HIDDEN_TABLES}


@app.get("/api/schema")
@require("explorer")
def schema():
    visible = object_names()
    tables = [t for t in query(
        "SELECT table_name AS name, table_type AS type, table_comment AS comment "
        "FROM information_schema.tables WHERE table_schema = DATABASE() ORDER BY table_name"
    ) if t["name"] in visible]
    columns = [c for c in query(
        "SELECT table_name AS tbl, column_name AS name, column_type AS type, is_nullable AS nullable, "
        "       column_key AS col_key, column_comment AS comment "
        "FROM information_schema.columns WHERE table_schema = DATABASE() "
        "ORDER BY table_name, ordinal_position"
    ) if c["tbl"] in visible]
    fks = [f for f in query(
        "SELECT table_name AS tbl, column_name AS col, referenced_table_name AS ref_tbl, "
        "       referenced_column_name AS ref_col, constraint_name AS name "
        "FROM information_schema.key_column_usage "
        "WHERE table_schema = DATABASE() AND referenced_table_name IS NOT NULL "
        "ORDER BY table_name, constraint_name, ordinal_position"
    ) if f["tbl"] in visible and f["ref_tbl"] in visible]
    for t in tables:
        t["rows"] = one(f"SELECT COUNT(*) AS n FROM `{t['name']}`")["n"] if t["type"] == "BASE TABLE" else None
    routines = query(
        "SELECT routine_name AS name, routine_type AS type FROM information_schema.routines "
        "WHERE routine_schema = DATABASE() ORDER BY routine_type, routine_name"
    )
    triggers = query(
        "SELECT trigger_name AS name, event_object_table AS tbl, action_timing AS timing, "
        "       event_manipulation AS event FROM information_schema.triggers "
        "WHERE trigger_schema = DATABASE() ORDER BY event_object_table, trigger_name"
    )
    return jsonify(tables=tables, columns=columns, foreign_keys=fks, routines=routines, triggers=triggers)


@app.get("/api/browse/<name>")
@require("explorer")
def browse(name):
    """Paginated rows of a table or view. Names are checked against
    information_schema, values are always passed as parameters."""
    names = object_names()
    if name not in names:
        return jsonify(error="Unknown table or view"), 404
    cols = [r["name"] for r in query(
        "SELECT column_name AS name FROM information_schema.columns "
        "WHERE table_schema = DATABASE() AND table_name = %s ORDER BY ordinal_position", (name,)
    )]
    try:
        page = max(int(request.args.get("page", 1)), 1)
    except ValueError:
        page = 1
    where, params = "", []
    col, val = request.args.get("col"), request.args.get("val")
    if col and val is not None and val != "":
        if col not in cols:
            return jsonify(error="Unknown column"), 400
        where = f" WHERE CAST(`{col}` AS CHAR) LIKE %s"
        params.append(val if request.args.get("exact") else f"%{val}%")
    sort = request.args.get("sort")
    order = ""
    if sort in cols:
        order = f" ORDER BY `{sort}` {'DESC' if request.args.get('desc') else 'ASC'}"
    total = one(f"SELECT COUNT(*) AS n FROM `{name}`{where}", params)["n"]
    rows = query(
        f"SELECT * FROM `{name}`{where}{order} LIMIT %s OFFSET %s",
        params + [PAGE_SIZE, (page - 1) * PAGE_SIZE],
    )
    return jsonify(name=name, type=names[name], columns=cols, rows=rows,
                   total=total, page=page, page_size=PAGE_SIZE)


# ---------------------------------------------------------------------------
# Command line
# ---------------------------------------------------------------------------
def _ask_password(login):
    while True:
        pwd = getpass.getpass("Password: ")
        problem = auth.password_problem(pwd, login)
        if problem:
            print(problem)
            continue
        if getpass.getpass("Confirm: ") == pwd:
            return pwd
        print("The two passwords are different.")


def cli(argv):
    parser = argparse.ArgumentParser(description="Sewing City - account administration")
    sub = parser.add_subparsers(dest="cmd")
    p_admin = sub.add_parser("create-admin", help="create an administrator account")
    p_admin.add_argument("login")
    p_admin.add_argument("--name", default="Administrator")
    p_reset = sub.add_parser("reset-password", help="give an account a temporary password")
    p_reset.add_argument("login")
    sub.add_parser("run", help="development server")
    args = parser.parse_args(argv)

    if args.cmd in (None, "run"):
        app.run(host="0.0.0.0", port=int(os.environ.get("PORT", "5000")),
                debug=os.environ.get("FLASK_DEBUG") == "1")
        return 0

    with app.app_context():
        login = args.login.strip().lower()
        if args.cmd == "create-admin":
            if auth.get_user(login=login):
                print(f"The account '{login}' already exists.")
                return 1
            auth.create_user(login, args.name, "ADMIN", _ask_password(login),
                             must_change=False, created_by="cli")
            print(f"Administrator '{login}' created.")
        elif args.cmd == "reset-password":
            u = auth.get_user(login=login)
            if not u:
                print(f"Account '{login}' not found.")
                return 1
            pwd = auth.temporary_password()
            from db import execute
            from werkzeug.security import generate_password_hash
            execute("UPDATE utilisateur SET mot_de_passe_hash = %s, doit_changer_mdp = TRUE, actif = TRUE, "
                    "echecs_connexion = 0, bloque_jusqua = NULL, version_session = version_session + 1 "
                    "WHERE id_utilisateur = %s", (generate_password_hash(pwd), u["id_utilisateur"]))
            print(f"Temporary password for '{login}': {pwd}")
            print("It must be changed at the next login.")
    return 0


if __name__ == "__main__":
    sys.exit(cli(sys.argv[1:]))
