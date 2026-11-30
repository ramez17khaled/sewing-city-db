"""Login, sessions, CSRF, lockout, password rules."""
import datetime

from conftest import PASSWORD, Session, flask_app, make_user

from db import one


def db_one(sql, params=None):
    with flask_app.app_context():
        return one(sql, params)


def test_health(session):
    r = session.get("/health")
    assert r.status_code == 200
    assert r.get_json()["status"] == "ok"


def test_pages_are_served(session):
    assert session.get("/login").status_code == 200
    assert session.get("/").status_code == 200


def test_security_headers(session):
    r = session.get("/api/auth/csrf")
    assert r.headers["X-Frame-Options"] == "DENY"
    assert r.headers["X-Content-Type-Options"] == "nosniff"
    assert "default-src 'self'" in r.headers["Content-Security-Policy"]
    assert r.headers["Cache-Control"] == "no-store"


def test_api_requires_login(session):
    for path in ("/api/summary", "/api/invoices", "/api/bank", "/api/schema", "/api/admin/users", "/api/me"):
        assert session.get(path).status_code == 401, path


def test_bootstrap_admin_created_from_environment(session):
    session.get("/api/auth/csrf")
    row = db_one("SELECT role, doit_changer_mdp FROM utilisateur WHERE login = 'ci.admin'")
    assert row is not None and row["role"] == "ADMIN"


def test_state_changing_requests_need_csrf(session):
    login = make_user("VENTE")
    r = session.post("/api/auth/login", {"login": login, "password": PASSWORD}, csrf=False)
    assert r.status_code == 403
    session.csrf = "wrong-token"
    assert session.login(login, PASSWORD).status_code == 403


def test_login_success_and_logout():
    s = Session()
    login = make_user("DIRECTION")
    r = s.login(login, PASSWORD)
    assert r.status_code == 200
    body = r.get_json()
    assert body["user"]["login"] == login
    assert "explorer" in body["sections"] and "admin" not in body["sections"]
    assert s.get("/api/summary").status_code == 200
    assert s.post("/api/auth/logout").status_code == 200
    assert s.get("/api/summary").status_code == 401


def test_session_cookie_is_httponly():
    s = Session()
    r = s.login(make_user("VENTE"), PASSWORD)
    cookie = r.headers.get("Set-Cookie", "")
    assert "sc_session=" in cookie and "HttpOnly" in cookie and "SameSite=Lax" in cookie


def test_wrong_password_is_refused_and_logged():
    s = Session()
    login = make_user("VENTE")
    r = s.login(login, "not-the-password-1")
    assert r.status_code == 401
    assert "incorrect" in r.get_json()["error"].lower()
    row = db_one("SELECT evenement FROM journal_connexion WHERE login = %s ORDER BY id_evenement DESC LIMIT 1", (login,))
    assert row["evenement"] == "ECHEC"


def test_unknown_login_gives_the_same_message():
    r = Session().login("nobody.here", "whatever-123")
    assert r.status_code == 401
    assert r.get_json()["error"] == "Incorrect login or password"


def test_account_locked_after_five_failures_then_unlocked_by_admin(admin):
    s = Session()
    login = make_user("VENTE")
    for _ in range(5):
        assert s.login(login, "bad-password-99").status_code == 401
    r = s.login(login, PASSWORD)  # even the right password is refused while locked
    assert r.status_code == 423
    uid = db_one("SELECT id_utilisateur FROM utilisateur WHERE login = %s", (login,))["id_utilisateur"]
    assert admin.post(f"/api/admin/users/{uid}/unlock").status_code == 200
    assert s.login(login, PASSWORD).status_code == 200


def test_passwords_are_hashed():
    login = make_user("VENTE")
    row = db_one("SELECT mot_de_passe_hash FROM utilisateur WHERE login = %s", (login,))
    assert row["mot_de_passe_hash"].startswith("scrypt:")
    assert PASSWORD not in row["mot_de_passe_hash"]


def test_first_login_forces_a_password_change():
    s = Session()
    login = make_user("VENTE", must_change=True)
    r = s.login(login, PASSWORD)
    assert r.status_code == 200 and r.get_json()["user"]["doit_changer_mdp"] is True
    blocked = s.get("/api/summary")
    assert blocked.status_code == 403 and blocked.get_json()["code"] == "password_change_required"
    # password rules
    for weak in ("short1", "onlyletterslong", "1234567890123", f"{login}-2026x"):
        r = s.post("/api/auth/password", {"current": PASSWORD, "new": weak})
        assert r.status_code == 400, weak
    assert s.post("/api/auth/password", {"current": "wrong", "new": "Another-pass-2026"}).status_code == 400
    r = s.post("/api/auth/password", {"current": PASSWORD, "new": "Another-pass-2026"})
    assert r.status_code == 200
    assert s.get("/api/summary").status_code == 200


def test_password_change_logs_out_other_sessions():
    login = make_user("VENTE")
    a, b = Session(), Session()
    assert a.login(login, PASSWORD).status_code == 200
    assert b.login(login, PASSWORD).status_code == 200
    assert a.post("/api/auth/password", {"current": PASSWORD, "new": "Brand-new-pass-77"}).status_code == 200
    assert a.get("/api/me").status_code == 200   # the session that changed it stays open
    assert b.get("/api/me").status_code == 401   # the other one is closed


def test_successful_login_updates_last_login():
    s = Session()
    login = make_user("VENTE")
    s.login(login, PASSWORD)
    row = db_one("SELECT derniere_connexion FROM utilisateur WHERE login = %s", (login,))
    assert row["derniere_connexion"] is not None
    assert datetime.datetime.now() - row["derniere_connexion"] < datetime.timedelta(minutes=5)
