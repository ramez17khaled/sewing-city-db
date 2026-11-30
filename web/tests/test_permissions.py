"""Role-based access, user administration, audit attribution."""
import datetime

import pytest
from conftest import PASSWORD, Session, flask_app, make_user, unique

from db import one

EXPECTED = {
    # path: roles allowed
    "/api/summary":    {"ADMIN", "DIRECTION", "VENTE", "COMPTABLE", "ACHAT", "PRODUCTION"},
    "/api/invoices":   {"ADMIN", "DIRECTION", "VENTE", "COMPTABLE"},
    "/api/orders":     {"ADMIN", "DIRECTION", "VENTE", "COMPTABLE", "ACHAT", "PRODUCTION"},
    "/api/clients":    {"ADMIN", "DIRECTION", "VENTE", "ACHAT", "COMPTABLE"},
    "/api/stock":      {"ADMIN", "DIRECTION", "ACHAT", "PRODUCTION"},
    "/api/bank":       {"ADMIN", "DIRECTION", "COMPTABLE"},
    "/api/audit":      {"ADMIN", "DIRECTION", "COMPTABLE"},
    "/api/schema":     {"ADMIN", "DIRECTION"},
    "/api/admin/users": {"ADMIN"},
}
ROLES = ["ADMIN", "DIRECTION", "VENTE", "COMPTABLE", "ACHAT", "PRODUCTION"]


@pytest.mark.parametrize("role", ROLES)
def test_each_role_sees_only_its_sections(login_as, role):
    s = login_as(role)
    for path, allowed in EXPECTED.items():
        expected = 200 if role in allowed else 403
        assert s.get(path).status_code == expected, f"{role} {path}"


def test_money_figures_hidden_from_non_finance_roles(login_as):
    prod = login_as("PRODUCTION").get("/api/summary").get_json()
    assert "reste_a_payer" not in prod and "caisse" not in prod and "statuts_factures" not in prod
    assert login_as("PRODUCTION").get("/api/turnover").status_code == 403
    compta = login_as("COMPTABLE").get("/api/summary").get_json()
    assert "reste_a_payer" in compta and "caisse" in compta


def _invoice_with_balance():
    with flask_app.app_context():
        return one("SELECT num_facture, devise FROM v_facture_situation WHERE reste >= 1 ORDER BY num_facture LIMIT 1")


@pytest.mark.parametrize("role,status", [("COMPTABLE", 201), ("VENTE", 201), ("DIRECTION", 403), ("PRODUCTION", 403)])
def test_who_can_record_a_payment(login_as, role, status):
    s = login_as(role)
    inv = _invoice_with_balance()
    r = s.post(f"/api/invoices/{inv['num_facture']}/payments", {
        "montant": 0.5, "devise": inv["devise"], "mode": "ESPECES", "num_emp": 10,
        "date": datetime.date.today().isoformat(), "description": "pytest",
    })
    assert r.status_code == status, r.get_json()


def test_database_rules_still_apply_through_the_api(login_as):
    s = login_as("COMPTABLE")
    inv = _invoice_with_balance()
    r = s.post(f"/api/invoices/{inv['num_facture']}/payments", {
        "montant": 99999999, "devise": inv["devise"], "mode": "ESPECES", "num_emp": 10,
        "date": datetime.date.today().isoformat(),
    })
    assert r.status_code == 400
    assert "exceeds the remaining balance" in r.get_json()["error"]


def test_audit_log_records_the_web_user(login_as):
    s = login_as("COMPTABLE")
    inv = _invoice_with_balance()
    r = s.post(f"/api/invoices/{inv['num_facture']}/payments", {
        "montant": 0.25, "devise": inv["devise"], "mode": "CHEQUE", "num_emp": 10,
        "date": datetime.date.today().isoformat(),
    })
    assert r.status_code == 201
    with flask_app.app_context():
        row = one("SELECT utilisateur FROM journal_audit WHERE nom_table = 'paiement' ORDER BY id_audit DESC LIMIT 1")
    # "login (mysql_user@host)": the web login AND the real MySQL session user
    assert row["utilisateur"].startswith(f"{s.username} (sc_web@")


def test_explorer_never_shows_accounts(login_as):
    s = login_as("DIRECTION")
    names = {t["name"] for t in s.get("/api/schema").get_json()["tables"]}
    assert "utilisateur" not in names and "journal_connexion" not in names
    assert "paiement" in names
    assert s.get("/api/browse/utilisateur").status_code == 404
    assert s.get("/api/browse/journal_connexion").status_code == 404


def test_browse_rejects_unknown_names(login_as):
    s = login_as("ADMIN")
    assert s.get("/api/browse/pays`;DROP").status_code == 404
    assert s.get("/api/browse/pays?col=nom_pays`&val=x").status_code == 400
    assert s.get("/api/browse/pays?col=nom_pays&val=Lebanon").get_json()["total"] == 1


# ---------------------------------------------------------------------------
# User administration
# ---------------------------------------------------------------------------
def test_admin_creates_a_user_with_a_temporary_password(admin):
    login = unique("new.vendeur")
    r = admin.post("/api/admin/users", {"login": login, "nom_affiche": "Nouveau Vendeur", "role": "VENTE"})
    assert r.status_code == 201
    temp = r.get_json()["mot_de_passe_temporaire"]
    assert len(temp) >= 10
    s = Session()
    me = s.login(login, temp).get_json()
    assert me["user"]["doit_changer_mdp"] is True and me["user"]["role"] == "VENTE"


def test_admin_create_validation(admin):
    assert admin.post("/api/admin/users", {"login": "Bad Login", "nom_affiche": "X", "role": "VENTE"}).status_code == 400
    assert admin.post("/api/admin/users", {"login": unique("x"), "nom_affiche": "X", "role": "BOSS"}).status_code == 400
    assert admin.post("/api/admin/users", {"login": unique("x"), "nom_affiche": "X", "role": "VENTE",
                                           "password": "weak"}).status_code == 400
    existing = make_user("VENTE")
    assert admin.post("/api/admin/users", {"login": existing, "nom_affiche": "X", "role": "VENTE"}).status_code == 400


def test_deactivating_a_user_closes_his_session(admin):
    login = make_user("VENTE")
    s = Session()
    assert s.login(login, PASSWORD).status_code == 200
    uid = _uid(login)
    assert admin.patch(f"/api/admin/users/{uid}", {"actif": False}).status_code == 200
    assert s.get("/api/me").status_code == 401
    assert Session().login(login, PASSWORD).status_code == 401


def test_role_change_takes_effect_immediately(admin):
    login = make_user("VENTE")
    s = Session()
    s.login(login, PASSWORD)
    assert s.get("/api/bank").status_code == 403
    admin.patch(f"/api/admin/users/{_uid(login)}", {"role": "COMPTABLE"})
    s2 = Session()
    s2.login(login, PASSWORD)
    assert s2.get("/api/bank").status_code == 200


def test_reset_password(admin):
    login = make_user("ACHAT")
    r = admin.post(f"/api/admin/users/{_uid(login)}/reset-password")
    assert r.status_code == 200
    temp = r.get_json()["mot_de_passe_temporaire"]
    assert Session().login(login, PASSWORD).status_code == 401
    assert Session().login(login, temp).get_json()["user"]["doit_changer_mdp"] is True


def test_admin_cannot_lock_himself_out(admin):
    me = admin.get("/api/me").get_json()["user"]
    r = admin.patch(f"/api/admin/users/{me['id']}", {"actif": False})
    assert r.status_code == 400
    r = admin.patch(f"/api/admin/users/{me['id']}", {"role": "VENTE"})
    assert r.status_code == 400


def test_company_settings(admin, login_as):
    r = admin.put("/api/admin/entreprise", {"nom_entreprise": "Sewing City", "annee_creation": 2006,
                                            "phone_1": "06690100", "phone_2": "70000100",
                                            "email": "contact@sewingcity.example"})
    assert r.status_code == 200 and r.get_json()["nom_entreprise"] == "Sewing City"
    assert admin.put("/api/admin/entreprise", {"nom_entreprise": ""}).status_code == 400
    assert login_as("VENTE").put("/api/admin/entreprise", {"nom_entreprise": "Hack", "phone_1": "1"}).status_code == 403


def test_security_log_is_admin_only(admin, login_as):
    assert admin.get("/api/admin/logins").status_code == 200
    assert login_as("DIRECTION").get("/api/admin/logins").status_code == 403


def _uid(login):
    with flask_app.app_context():
        return one("SELECT id_utilisateur FROM utilisateur WHERE login = %s", (login,))["id_utilisateur"]
