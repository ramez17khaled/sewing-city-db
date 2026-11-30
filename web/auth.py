"""
Authentication, permissions and user administration.

* Accounts live in the `utilisateur` table and are managed by the company's
  administrators from the "Utilisateurs" tab (or the command line).
* Passwords are stored as scrypt hashes (werkzeug); never in clear text.
* Sessions are signed cookies; every request reloads the account, so a
  deactivated account or a changed role takes effect immediately.
* Unsafe requests (POST / PUT / PATCH / DELETE) need the CSRF token.
* 5 failed logins lock the account for 15 minutes.
"""
import os
import secrets
import string
import time
from functools import wraps

from flask import Blueprint, current_app, g, jsonify, request, session
from werkzeug.security import check_password_hash, generate_password_hash

from db import execute, one, query, set_app_user
from _version import __version__

bp = Blueprint("auth", __name__)

ROLES = ["ADMIN", "DIRECTION", "VENTE", "COMPTABLE", "ACHAT", "PRODUCTION"]
ROLE_LABELS = {
    "ADMIN": "Administrator", "DIRECTION": "Management", "VENTE": "Sales",
    "COMPTABLE": "Accounting", "ACHAT": "Purchasing", "PRODUCTION": "Production",
}

# Which roles may use each section of the interface / API
PERMISSIONS = {
    "dashboard": set(ROLES),
    "factures":  {"ADMIN", "DIRECTION", "VENTE", "COMPTABLE"},
    "paiement":  {"ADMIN", "VENTE", "COMPTABLE"},
    "commandes": {"ADMIN", "DIRECTION", "VENTE", "COMPTABLE", "ACHAT", "PRODUCTION"},
    "tiers":     {"ADMIN", "DIRECTION", "VENTE", "ACHAT", "COMPTABLE"},
    "stock":     {"ADMIN", "DIRECTION", "ACHAT", "PRODUCTION"},
    "banque":    {"ADMIN", "DIRECTION", "COMPTABLE"},
    "audit":     {"ADMIN", "DIRECTION", "COMPTABLE"},
    "explorer":  {"ADMIN", "DIRECTION"},
    "admin":     {"ADMIN"},
    # data entry
    "catalogue":        set(ROLES),                      # read the product catalogue
    "clients_edit":     {"ADMIN", "VENTE"},              # create / edit clients
    "produits_edit":    {"ADMIN", "VENTE"},              # create / edit products and models
    "commandes_edit":   {"ADMIN", "VENTE"},              # create orders, change their products, cancel
    "statut_commande":  {"ADMIN", "VENTE", "PRODUCTION"},  # move an order through the workshop
    "facturer":         {"ADMIN", "VENTE", "COMPTABLE"},  # invoice an order
    "achat_edit":       {"ADMIN", "ACHAT"},              # suppliers, raw materials, deliveries, order supplier
    # human resources, purchasing, production, bank, reference lists
    "moi":              set(ROLES),                      # "Mon espace": own salary, work, account
    "rh":               {"ADMIN", "DIRECTION", "COMPTABLE"},  # employee records (salaries)
    "rh_edit":          {"ADMIN", "COMPTABLE"},          # create / edit employee records
    "achats":           {"ADMIN", "DIRECTION", "ACHAT", "COMPTABLE"},  # suppliers & deliveries tab
    "production_edit":  {"ADMIN", "PRODUCTION"},         # record a production
    "banque_edit":      {"ADMIN", "COMPTABLE"},          # deposits, salaries, supplier payments
    "references":       {"ADMIN"},                       # reference lists
}

# Order statuses each role may set by hand (LIVREE is set by invoicing)
STATUS_BY_ROLE = {
    "ADMIN":      {"EN_ATTENTE", "EN_PRODUCTION", "PRETE", "ANNULEE"},
    "VENTE":      {"EN_ATTENTE", "EN_PRODUCTION", "PRETE", "ANNULEE"},
    "PRODUCTION": {"EN_PRODUCTION", "PRETE"},
}

MAX_FAILURES = int(os.environ.get("SC_MAX_LOGIN_FAILURES", "5"))
LOCK_MINUTES = int(os.environ.get("SC_LOCK_MINUTES", "15"))
MIN_PASSWORD_LENGTH = 10
# Same cost as a real check when the login does not exist (no user enumeration by timing)
_DUMMY_HASH = generate_password_hash("not-a-real-password-0")
# Per-IP throttle (per process) on top of the per-account lock
_ip_attempts = {}
IP_WINDOW_SECONDS = 300
IP_MAX_ATTEMPTS = int(os.environ.get("SC_IP_MAX_ATTEMPTS", "30"))


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
def client_ip():
    return request.remote_addr or "?"


def log_event(login, evenement, user_id=None, details=None):
    execute(
        "INSERT INTO journal_connexion (login, id_utilisateur, evenement, adresse_ip, details) "
        "VALUES (%s, %s, %s, %s, %s)",
        (login[:50], user_id, evenement, client_ip(), (details or "")[:255] or None),
    )


def password_problem(password, login=""):
    """Returns an error message, or None when the password is acceptable."""
    if not isinstance(password, str) or len(password) < MIN_PASSWORD_LENGTH:
        return f"The password must contain at least {MIN_PASSWORD_LENGTH} characters."
    if len(password) > 128:
        return "The password is too long (128 characters maximum)."
    if not any(c.isalpha() for c in password) or not any(c.isdigit() for c in password):
        return "The password must contain at least one letter and one digit."
    if login and login.lower() in password.lower():
        return "The password must not contain the login."
    return None


def temporary_password():
    alphabet = string.ascii_letters + string.digits
    while True:
        pwd = "".join(secrets.choice(alphabet) for _ in range(14))
        if any(c.isdigit() for c in pwd) and any(c.isalpha() for c in pwd):
            return pwd


def public_user(u):
    return {
        "id": u["id_utilisateur"], "login": u["login"], "nom_affiche": u["nom_affiche"],
        "email": u["email"], "role": u["role"], "role_label": ROLE_LABELS[u["role"]],
        "num_emp": u["num_emp"], "actif": bool(u["actif"]),
        "doit_changer_mdp": bool(u["doit_changer_mdp"]),
        "bloque": bool(u.get("bloque_actif")),
        "derniere_connexion": u["derniere_connexion"], "date_creation": u["date_creation"],
        "cree_par": u["cree_par"],
    }


def sections_for(role):
    return sorted(s for s, roles in PERMISSIONS.items() if role in roles)


USER_COLUMNS = (
    "id_utilisateur, login, nom_affiche, email, role, mot_de_passe_hash, num_emp, actif, "
    "doit_changer_mdp, echecs_connexion, bloque_jusqua, version_session, derniere_connexion, "
    "date_creation, cree_par, (bloque_jusqua IS NOT NULL AND bloque_jusqua > NOW()) AS bloque_actif"
)


def get_user(user_id=None, login=None):
    if user_id is not None:
        return one(f"SELECT {USER_COLUMNS} FROM utilisateur WHERE id_utilisateur = %s", (user_id,))
    return one(f"SELECT {USER_COLUMNS} FROM utilisateur WHERE login = %s", (login,))


def create_user(login, nom_affiche, role, password, email=None, num_emp=None,
                must_change=True, created_by=None):
    execute(
        "INSERT INTO utilisateur (login, nom_affiche, email, role, mot_de_passe_hash, num_emp, "
        "doit_changer_mdp, cree_par) VALUES (%s, %s, %s, %s, %s, %s, %s, %s)",
        (login, nom_affiche, email or None, role, generate_password_hash(password),
         num_emp or None, bool(must_change), created_by),
    )
    return get_user(login=login)


def bootstrap_admin():
    """Creates the first administrator from SC_ADMIN_LOGIN / SC_ADMIN_PASSWORD
    when the database has no administrator yet. Runs once per process."""
    login = os.environ.get("SC_ADMIN_LOGIN", "").strip().lower()
    password = os.environ.get("SC_ADMIN_PASSWORD", "")
    if not login or not password:
        return
    if one("SELECT 1 AS x FROM utilisateur WHERE role = 'ADMIN' LIMIT 1"):
        return
    if "change-me" in password.lower():
        raise RuntimeError("SC_ADMIN_PASSWORD refused: it still has the example value from .env.example")
    problem = password_problem(password, login)
    if problem:
        raise RuntimeError(f"SC_ADMIN_PASSWORD refused: {problem}")
    create_user(login, os.environ.get("SC_ADMIN_NAME", "Administrator"), "ADMIN", password,
                must_change=True, created_by="bootstrap")
    log_event(login, "COMPTE_CREE", details="first administrator (environment variables)")


# ---------------------------------------------------------------------------
# Request hooks
# ---------------------------------------------------------------------------
_bootstrapped = False


@bp.before_app_request
def load_user():
    global _bootstrapped
    if not (request.path.startswith("/api/") or request.path.startswith("/factures/")):
        return
    if not _bootstrapped:
        try:
            bootstrap_admin()
        except RuntimeError as err:
            # Invalid SC_ADMIN_PASSWORD: explain it in the logs, keep the app running
            current_app.logger.error("%s - no administrator was created. Fix it in .env and restart.", err)
        _bootstrapped = True

    g.user = None
    uid = session.get("uid")
    max_age = current_app.permanent_session_lifetime.total_seconds()
    if uid and time.time() - session.get("iat", 0) > max_age:
        session.clear()          # absolute lifetime reached: log in again
        uid = None
    if uid:
        u = get_user(user_id=uid)
        if u and u["actif"] and u["version_session"] == session.get("sv"):
            g.user = u
            set_app_user(u["login"])
        else:
            session.clear()

    # CSRF protection for every state-changing request
    if request.method in ("POST", "PUT", "PATCH", "DELETE"):
        token = session.get("csrf")
        sent = request.headers.get("X-CSRF-Token", "")
        if not token or not secrets.compare_digest(token, sent):
            return jsonify(error="Missing or invalid CSRF token. Reload the page."), 403


def require(section, allow_password_change=False):
    """Decorator: the user must be logged in and have access to `section`."""
    def decorator(view):
        @wraps(view)
        def wrapper(*args, **kwargs):
            u = g.get("user")
            if not u:
                return jsonify(error="Authentication required"), 401
            if u["doit_changer_mdp"] and not allow_password_change:
                return jsonify(error="You must change your password", code="password_change_required"), 403
            if section and u["role"] not in PERMISSIONS[section]:
                return jsonify(error="Access denied for your role"), 403
            return view(*args, **kwargs)
        return wrapper
    return decorator


# ---------------------------------------------------------------------------
# Login / logout / password
# ---------------------------------------------------------------------------
@bp.get("/api/auth/csrf")
def csrf():
    if "csrf" not in session:
        session["csrf"] = secrets.token_urlsafe(32)
    return jsonify(token=session["csrf"])


def _ip_throttled():
    now = time.time()
    hits = [t for t in _ip_attempts.get(client_ip(), []) if now - t < IP_WINDOW_SECONDS]
    _ip_attempts[client_ip()] = hits
    return len(hits) >= IP_MAX_ATTEMPTS


@bp.post("/api/auth/login")
def login():
    data = request.get_json(silent=True) or {}
    login_name = str(data.get("login", "")).strip().lower()[:50]
    password = str(data.get("password", ""))
    if _ip_throttled():
        return jsonify(error="Too many attempts from this address. Try again later."), 429
    _ip_attempts.setdefault(client_ip(), []).append(time.time())

    u = get_user(login=login_name) if login_name else None
    if u and u["bloque_actif"]:
        check_password_hash(_DUMMY_HASH, password)
        log_event(login_name, "BLOQUE", u["id_utilisateur"], "login attempt while locked")
        return jsonify(error=f"Account locked after too many failed attempts. Try again in {LOCK_MINUTES} minutes "
                             "or ask an administrator to unlock it."), 423

    valid = check_password_hash(u["mot_de_passe_hash"] if u else _DUMMY_HASH, password)
    if not u or not valid or not u["actif"]:
        if u:
            failures = u["echecs_connexion"] + 1
            if failures >= MAX_FAILURES:
                execute("UPDATE utilisateur SET echecs_connexion = 0, "
                        "bloque_jusqua = NOW() + INTERVAL %s MINUTE WHERE id_utilisateur = %s",
                        (LOCK_MINUTES, u["id_utilisateur"]))
                log_event(login_name, "BLOQUE", u["id_utilisateur"], f"{failures} failures")
            else:
                execute("UPDATE utilisateur SET echecs_connexion = %s WHERE id_utilisateur = %s",
                        (failures, u["id_utilisateur"]))
        log_event(login_name or "?", "ECHEC", u["id_utilisateur"] if u else None,
                  "inactive account" if (u and valid and not u["actif"]) else None)
        return jsonify(error="Incorrect login or password"), 401

    execute("UPDATE utilisateur SET echecs_connexion = 0, bloque_jusqua = NULL, "
            "derniere_connexion = NOW() WHERE id_utilisateur = %s", (u["id_utilisateur"],))
    session.clear()
    session.permanent = True
    session["uid"] = u["id_utilisateur"]
    session["sv"] = u["version_session"]
    session["iat"] = int(time.time())
    session["csrf"] = secrets.token_urlsafe(32)
    g.user = u
    log_event(login_name, "SUCCES", u["id_utilisateur"])
    return jsonify(me_payload(u))


@bp.post("/api/auth/logout")
def logout():
    u = g.get("user")
    if u:
        # Sessions are signed cookies: bumping the version makes any copy of
        # this cookie (and the user's other sessions) invalid immediately.
        execute("UPDATE utilisateur SET version_session = version_session + 1 WHERE id_utilisateur = %s",
                (u["id_utilisateur"],))
        log_event(u["login"], "DECONNEXION", u["id_utilisateur"])
    session.clear()
    return jsonify(ok=True)


def me_payload(u):
    return {
        "user": public_user(u), "sections": sections_for(u["role"]),
        "csrf": session.get("csrf"), "version": __version__,
        "statuts": sorted(STATUS_BY_ROLE.get(u["role"], set())),
        "entreprise": (one("SELECT nom_entreprise FROM entreprise WHERE id_entreprise = 1") or {}).get("nom_entreprise"),
    }


@bp.get("/api/me")
@require(None, allow_password_change=True)
def me():
    return jsonify(me_payload(g.user))


@bp.post("/api/auth/password")
@require(None, allow_password_change=True)
def change_password():
    data = request.get_json(silent=True) or {}
    u = g.user
    if not check_password_hash(u["mot_de_passe_hash"], str(data.get("current", ""))):
        return jsonify(error="Incorrect current password"), 400
    new = str(data.get("new", ""))
    problem = password_problem(new, u["login"])
    if problem:
        return jsonify(error=problem), 400
    if check_password_hash(u["mot_de_passe_hash"], new):
        return jsonify(error="The new password must be different from the current one."), 400
    execute("UPDATE utilisateur SET mot_de_passe_hash = %s, doit_changer_mdp = FALSE, "
            "version_session = version_session + 1 WHERE id_utilisateur = %s",
            (generate_password_hash(new), u["id_utilisateur"]))
    session["sv"] = u["version_session"] + 1  # keep this session, log out the others
    log_event(u["login"], "MDP_CHANGE", u["id_utilisateur"])
    return jsonify(me_payload(get_user(user_id=u["id_utilisateur"])))


# ---------------------------------------------------------------------------
# User administration (role ADMIN)
# ---------------------------------------------------------------------------
@bp.get("/api/admin/users")
@require("admin")
def list_users():
    rows = query(f"SELECT {USER_COLUMNS} FROM utilisateur ORDER BY actif DESC, login")
    return jsonify(users=[public_user(r) for r in rows], roles=[
        {"code": r, "label": ROLE_LABELS[r], "sections": sections_for(r)} for r in ROLES])


@bp.get("/api/admin/employees")
@require("admin")
def list_employees_for_link():
    return jsonify(query(
        "SELECT e.num_emp, CONCAT(p.prenom_pers, ' ', p.nom_pers) AS nom_complet, d.nom_dept, "
        "       u.login AS compte "
        "FROM employe e JOIN personne p ON p.num_pers = e.num_emp "
        "JOIN departement d ON d.id_dept = e.id_dept "
        "LEFT JOIN utilisateur u ON u.num_emp = e.num_emp "
        "WHERE e.actif ORDER BY nom_complet"))


def _validate_fields(data, creating):
    errors = []
    if creating:
        login_name = str(data.get("login", "")).strip().lower()
        if not login_name or not all(c in string.ascii_lowercase + string.digits + "._-" for c in login_name) \
                or not 3 <= len(login_name) <= 50:
            errors.append("Login: 3 to 50 characters (lowercase letters, digits, . _ -).")
    if "nom_affiche" in data and not str(data.get("nom_affiche") or "").strip():
        errors.append("The display name is required.")
    if "role" in data and data.get("role") not in ROLES:
        errors.append("Unknown role.")
    return errors


def _active_admins(excluding_id=None):
    row = one("SELECT COUNT(*) AS n FROM utilisateur WHERE role = 'ADMIN' AND actif "
              "AND id_utilisateur <> %s", (excluding_id or 0,))
    return row["n"]


@bp.post("/api/admin/users")
@require("admin")
def admin_create_user():
    data = request.get_json(silent=True) or {}
    data.setdefault("nom_affiche", "")
    errors = _validate_fields(data, creating=True)
    password = data.get("password") or temporary_password()
    login_name = str(data.get("login", "")).strip().lower()
    problem = password_problem(password, login_name)
    if problem:
        errors.append(problem)
    if errors:
        return jsonify(error=" ".join(errors)), 400
    if get_user(login=login_name):
        return jsonify(error="This login already exists."), 400
    u = create_user(login_name, str(data["nom_affiche"]).strip(), data["role"], password,
                    email=(data.get("email") or "").strip() or None, num_emp=data.get("num_emp") or None,
                    must_change=True, created_by=g.user["login"])
    log_event(login_name, "COMPTE_CREE", u["id_utilisateur"], f"by {g.user['login']}, role {data['role']}")
    # The temporary password is shown ONCE to the administrator, never stored in clear
    return jsonify(user=public_user(u), mot_de_passe_temporaire=password), 201


@bp.patch("/api/admin/users/<int:user_id>")
@require("admin")
def admin_update_user(user_id):
    u = get_user(user_id=user_id)
    if not u:
        return jsonify(error="User not found"), 404
    data = request.get_json(silent=True) or {}
    errors = _validate_fields(data, creating=False)
    if errors:
        return jsonify(error=" ".join(errors)), 400

    new_role = data.get("role", u["role"])
    new_active = bool(data.get("actif", u["actif"]))
    if user_id == g.user["id_utilisateur"] and (not new_active or new_role != "ADMIN"):
        return jsonify(error="You cannot deactivate your own account or remove your own administrator role."), 400
    if u["role"] == "ADMIN" and (new_role != "ADMIN" or not new_active) and _active_admins(user_id) == 0:
        return jsonify(error="Not possible: at least one active administrator must remain."), 400

    security_change = new_role != u["role"] or new_active != bool(u["actif"])
    execute(
        "UPDATE utilisateur SET nom_affiche = %s, email = %s, role = %s, num_emp = %s, actif = %s, "
        "version_session = version_session + %s WHERE id_utilisateur = %s",
        (str(data.get("nom_affiche", u["nom_affiche"])).strip(),
         (data.get("email", u["email"]) or "").strip() or None,
         new_role, data.get("num_emp", u["num_emp"]) or None, new_active,
         1 if security_change else 0, user_id),
    )
    changes = ", ".join(f"{k}={data[k]}" for k in ("role", "actif") if k in data)
    log_event(u["login"], "COMPTE_MODIFIE", user_id, f"by {g.user['login']} {changes}".strip())
    return jsonify(user=public_user(get_user(user_id=user_id)))


@bp.post("/api/admin/users/<int:user_id>/reset-password")
@require("admin")
def admin_reset_password(user_id):
    u = get_user(user_id=user_id)
    if not u:
        return jsonify(error="User not found"), 404
    password = temporary_password()
    execute("UPDATE utilisateur SET mot_de_passe_hash = %s, doit_changer_mdp = TRUE, echecs_connexion = 0, "
            "bloque_jusqua = NULL, version_session = version_session + 1 WHERE id_utilisateur = %s",
            (generate_password_hash(password), user_id))
    if user_id == g.user["id_utilisateur"]:
        session["sv"] = u["version_session"] + 1
    log_event(u["login"], "MDP_REINITIALISE", user_id, f"by {g.user['login']}")
    return jsonify(mot_de_passe_temporaire=password, user=public_user(get_user(user_id=user_id)))


@bp.post("/api/admin/users/<int:user_id>/unlock")
@require("admin")
def admin_unlock(user_id):
    count, _ = execute("UPDATE utilisateur SET echecs_connexion = 0, bloque_jusqua = NULL "
                       "WHERE id_utilisateur = %s", (user_id,))
    if not count and not get_user(user_id=user_id):
        return jsonify(error="User not found"), 404
    u = get_user(user_id=user_id)
    log_event(u["login"], "COMPTE_MODIFIE", user_id, f"unlocked by {g.user['login']}")
    return jsonify(user=public_user(u))


@bp.get("/api/admin/logins")
@require("admin")
def admin_logins():
    return jsonify(query(
        "SELECT id_evenement, date_evenement, login, evenement, adresse_ip, details "
        "FROM journal_connexion ORDER BY id_evenement DESC LIMIT 300"))


@bp.get("/api/admin/entreprise")
@require("admin")
def get_company():
    return jsonify(one("SELECT nom_entreprise, annee_creation, phone_1, phone_2, email "
                       "FROM entreprise WHERE id_entreprise = 1") or {})


@bp.put("/api/admin/entreprise")
@require("admin")
def update_company():
    d = request.get_json(silent=True) or {}
    if not str(d.get("nom_entreprise") or "").strip() or not str(d.get("phone_1") or "").strip():
        return jsonify(error="The name and the first phone number are required."), 400
    execute(
        "INSERT INTO entreprise (id_entreprise, nom_entreprise, annee_creation, phone_1, phone_2, email) "
        "VALUES (1, %s, %s, %s, %s, %s) AS n ON DUPLICATE KEY UPDATE nom_entreprise = n.nom_entreprise, "
        "annee_creation = n.annee_creation, phone_1 = n.phone_1, phone_2 = n.phone_2, email = n.email",
        (d["nom_entreprise"].strip(), int(d.get("annee_creation") or 2000), d["phone_1"].strip(),
         (d.get("phone_2") or "").strip() or None, (d.get("email") or "").strip() or None),
    )
    return get_company()
