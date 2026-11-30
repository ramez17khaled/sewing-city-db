"""Security: least privilege of the database account, sessions, secrets, headers."""
import time

import pymysql
import pytest
from conftest import PASSWORD, Session, flask_app, make_user

import app as app_module
from db import query


def run_as_web_account(sql):
    with flask_app.app_context():
        query(sql)


# ---------------------------------------------------------------------------
# The web application's MySQL account (the tests run with it)
# ---------------------------------------------------------------------------
@pytest.mark.parametrize("sql", [
    "CALL sp_purger_journaux(365, @n)",
    "CALL sp_creer_commande(17, CURDATE(), NULL, @n)",
])
def test_web_account_cannot_run_procedures_it_does_not_use(sql):
    with pytest.raises(pymysql.err.OperationalError) as err:
        run_as_web_account(sql)
    assert err.value.args[0] == 1370   # execute command denied


@pytest.mark.parametrize("method,path", [
    ("post", "/api/bank/salaries"), ("post", "/api/bank/deposit"), ("post", "/api/bank/supplier-payment"),
    ("post", "/api/hr/employees"), ("get", "/api/hr/employees"), ("get", "/api/bank/salaries/preview?mois=2026-01"),
])
@pytest.mark.parametrize("role", ["VENTE", "ACHAT", "PRODUCTION"])
def test_money_and_hr_operations_need_the_right_role(login_as, role, method, path):
    s = login_as(role)
    r = s.get(path) if method == "get" else s.post(path, {})
    assert r.status_code == 403, (role, path)


@pytest.mark.parametrize("sql", [
    "UPDATE journal_audit SET utilisateur = 'x'",
    "DELETE FROM journal_audit",
    "DELETE FROM journal_connexion",
    "DELETE FROM utilisateur",
    "DELETE FROM paiement",
    "UPDATE paiement SET montant_paie = 1",
    "INSERT INTO transaction_bancaire (date_trans, valeur_trans, id_type, id_arg, id_brh) VALUES (CURDATE(), 1, 1, 1, 1)",
    "DROP TABLE pays",
    "CREATE TABLE pirate (x INT)",
])
def test_web_account_cannot_write_directly(sql):
    with pytest.raises(pymysql.err.OperationalError) as err:
        run_as_web_account(sql)
    assert err.value.args[0] in (1142, 1044)   # command denied


def test_web_account_cannot_read_other_databases():
    with pytest.raises(pymysql.err.OperationalError):
        run_as_web_account("SELECT * FROM mysql.user")


# ---------------------------------------------------------------------------
# Sessions
# ---------------------------------------------------------------------------
def test_logout_invalidates_a_copied_session_cookie():
    s = Session()
    s.login(make_user("VENTE"), PASSWORD)
    stolen = s.client.get_cookie("sc_session").value
    assert s.post("/api/auth/logout").status_code == 200
    thief = flask_app.test_client()
    thief.set_cookie("sc_session", stolen)
    assert thief.get("/api/me").status_code == 401


def test_session_has_an_absolute_lifetime():
    s = Session()
    s.login(make_user("VENTE"), PASSWORD)
    assert s.get("/api/me").status_code == 200
    with s.client.session_transaction() as sess:
        sess["iat"] = int(time.time()) - 9 * 3600     # logged in 9 hours ago (limit: 8)
    assert s.get("/api/me").status_code == 401


def test_session_without_login_time_is_refused():
    s = Session()
    s.login(make_user("VENTE"), PASSWORD)
    with s.client.session_transaction() as sess:
        sess.pop("iat")
    assert s.get("/api/me").status_code == 401


# ---------------------------------------------------------------------------
# Secrets and headers
# ---------------------------------------------------------------------------
@pytest.mark.parametrize("value", [None, "", "change-me-secret-key", "CHANGE-ME-and-something-long-enough-1234", "short-key-123"])
def test_example_or_weak_secrets_are_refused(value):
    with pytest.raises(RuntimeError):
        app_module.check_secret("SECRET_KEY", value, min_length=32)


def test_strong_secret_is_accepted():
    value = "Jx8v1Qk2mZ0rT5yW9uE3aS7dF6gH4jK0"
    assert app_module.check_secret("SECRET_KEY", value, min_length=32) == value


def test_admin_bootstrap_refuses_the_example_password(monkeypatch):
    import auth
    monkeypatch.setenv("SC_ADMIN_LOGIN", "nobody.admin")
    monkeypatch.setenv("SC_ADMIN_PASSWORD", "change-me-first-password-2026")
    with flask_app.app_context():
        monkeypatch.setattr(auth, "one", lambda *a, **k: None)   # pretend no administrator exists
        with pytest.raises(RuntimeError, match="example value"):
            auth.bootstrap_admin()


def test_security_headers_present():
    r = Session().get("/login")
    assert "camera=()" in r.headers["Permissions-Policy"]
    assert r.headers["Cross-Origin-Opener-Policy"] == "same-origin"
    assert r.headers["Cache-Control"] == "no-store"
    assert "Strict-Transport-Security" not in r.headers      # only when served over HTTPS


def test_hsts_when_cookies_are_secure(monkeypatch):
    monkeypatch.setitem(flask_app.config, "SESSION_COOKIE_SECURE", True)
    r = flask_app.test_client().get("/health")
    assert r.headers["Strict-Transport-Security"].startswith("max-age=31536000")
