"""HR, My space, purchasing, production, bank operations, reference lists, invoice printing."""
import datetime
import secrets

import pytest
from conftest import PASSWORD, Session, flask_app, make_user

from db import one

TODAY = datetime.date.today().isoformat()


def db_one(sql, params=None):
    with flask_app.app_context():
        return one(sql, params)


def stock_of(num_mat):
    return float(db_one("SELECT stock FROM v_stock_matiere WHERE num_mat = %s", (num_mat,))["stock"])


def new_employee(s, **extra):
    data = {"prenom": "Test", "nom": f"Emp{secrets.token_hex(2)}", "prenom_pere_emp": "Father",
            "datenais_emp": "1995-04-12", "phone": "70 123 456", "num_vil": 1, "nouvelle_rue": "Test Street",
            "id_dept": 4, "num_spec": 2, "date_embauche": "2020-01-01", "salaire_base": "600",
            "devise": "USD", "id_brh": 1, "num_compte": f"T-{secrets.token_hex(4)}"}
    data.update(extra)
    r = s.post("/api/hr/employees", data)
    assert r.status_code == 201, r.get_json()
    return r.get_json()["num_emp"]


# ---------------------------------------------------------------------------
# Human resources
# ---------------------------------------------------------------------------
def test_accounting_manages_employee_records(login_as):
    compta = login_as("COMPTABLE")
    emp = new_employee(compta)
    row = next(e for e in compta.get("/api/hr/employees").get_json() if e["num_emp"] == emp)
    assert row["nom_dept"] == "Production" and row["salaire_base"] == 600 and row["adresse_complete"].startswith("Test Street")
    data = {k: row[k] for k in ("prenom_pers", "nom_pers")}
    r = compta.patch(f"/api/hr/employees/{emp}", {
        "prenom": data["prenom_pers"], "nom": data["nom_pers"], "prenom_pere_emp": "Father", "datenais_emp": "1995-04-12",
        "num_vil": row["num_vil"], "num_rue": row["num_rue"], "id_dept": 3, "num_spec": 7, "date_embauche": "2020-01-01",
        "salaire_base": "750", "devise": "USD", "id_brh": "", "num_compte": "", "actif": False})
    assert r.status_code == 200, r.get_json()
    row = db_one("SELECT id_dept, salaire_base, id_brh, actif FROM employe WHERE num_emp = %s", (emp,))
    assert (row["id_dept"], float(row["salaire_base"]), row["id_brh"], row["actif"]) == (3, 750.0, None, 0)


def test_employee_validation(login_as):
    compta = login_as("COMPTABLE")
    base = {"prenom": "A", "nom": "B", "prenom_pere_emp": "C", "datenais_emp": "1990-01-01", "id_dept": 4,
            "num_spec": 2, "date_embauche": "2020-01-01", "salaire_base": "500", "devise": "USD"}
    assert compta.post("/api/hr/employees", {**base, "datenais_emp": ""}).status_code == 400
    assert compta.post("/api/hr/employees", {**base, "id_brh": 1}).status_code == 400            # branch without account
    assert compta.post("/api/hr/employees", {**base, "salaire_base": "0"}).status_code == 400
    r = compta.post("/api/hr/employees", {**base, "datenais_emp": "2015-01-01"})                 # 11 years old at hiring
    assert r.status_code == 400 and "16" in r.get_json()["error"]


def test_hr_access_by_role(login_as):
    assert login_as("DIRECTION").get("/api/hr/employees").status_code == 200
    assert login_as("DIRECTION").post("/api/hr/employees", {}).status_code == 403
    for role in ("VENTE", "ACHAT", "PRODUCTION"):
        assert login_as(role).get("/api/hr/employees").status_code == 403


# ---------------------------------------------------------------------------
# Mon espace
# ---------------------------------------------------------------------------
def test_my_space_shows_my_own_salary_only(login_as):
    compta = login_as("COMPTABLE")
    digits = f"{secrets.randbelow(10**8):08d}"
    emp = new_employee(compta, num_compte=f"NB-{digits}")
    month = f"{secrets.randbelow(60) + 2035}-{secrets.randbelow(12) + 1:02d}"
    assert compta.post("/api/bank/salaries", {"mois": month, "date": TODAY}).status_code == 200
    login = make_user("PRODUCTION", num_emp=emp)
    s = Session()
    s.login(login, PASSWORD)
    d = s.get("/api/me/space").get_json()
    assert d["employe"]["num_emp"] == emp and d["employe"]["salaire_base"] == 600
    assert d["employe"]["num_compte"] == f"•••• {digits[-4:]}"   # account number masked
    assert any(sal["mois"] == f"{month}" for sal in d["salaires"])   # the salary just paid
    assert d["salaires"][0]["montant"] == 600
    assert s.get("/api/hr/employees").status_code == 403       # but not the other employees


def test_my_space_without_employee_record(login_as):
    d = login_as("VENTE").get("/api/me/space").get_json()
    assert d["employe"] is None and d["compte"]["role"] == "VENTE"


# ---------------------------------------------------------------------------
# Purchasing
# ---------------------------------------------------------------------------
def test_purchasing_supplier_material_delivery(login_as):
    achat = login_as("ACHAT")
    r = achat.post("/api/suppliers", {"raison_sociale": f"Fabrics {secrets.token_hex(2)}", "prenom": "Ali", "nom": "Saad",
                                      "phone": "06 123 456", "num_vil": 1, "num_rue": 1})
    assert r.status_code == 201, r.get_json()
    frs = r.get_json()["num_frs"]
    assert achat.patch(f"/api/suppliers/{frs}", {"raison_sociale": "Fabrics Renamed", "prenom": "Ali", "nom": "Saad"}).status_code == 200
    r = achat.post("/api/materials", {"nom_mat": f"Linen {secrets.token_hex(2)}", "desc_mat": "test", "num_marq": 1,
                                      "num_unitm": 1, "seuil_alerte": 10})
    assert r.status_code == 201
    mat = r.get_json()["num_mat"]
    assert stock_of(mat) == 0
    r = achat.post("/api/deliveries", {"num_frs": frs, "date": TODAY, "devise": "USD",
                                       "lignes": [{"num_mat": mat, "qte": "120.5", "prix_unitaire": "3,75"},
                                                  {"num_mat": 1, "qte": 10, "prix_unitaire": 4}]})
    assert r.status_code == 201, r.get_json()
    assert stock_of(mat) == 120.5
    detail = achat.get(f"/api/deliveries/{r.get_json()['num_bl']}").get_json()
    assert len(detail["lignes"]) == 2
    assert achat.patch(f"/api/materials/{mat}", {"nom_mat": f"Washed linen {secrets.token_hex(2)}", "num_marq": 1,
                                                 "num_unitm": 1, "seuil_alerte": 200}).status_code == 200
    assert db_one("SELECT a_commander FROM v_stock_matiere WHERE num_mat = %s", (mat,))["a_commander"] == 1


def test_delivery_validation(login_as):
    achat = login_as("ACHAT")
    for lignes in ([], [{"num_mat": 1, "qte": 0, "prix_unitaire": 1}],
                   [{"num_mat": 1, "qte": 1, "prix_unitaire": 1}, {"num_mat": 1, "qte": 2, "prix_unitaire": 1}],
                   [{"num_mat": 1, "qte": 1, "prix_unitaire": -1}]):
        assert achat.post("/api/deliveries", {"num_frs": 13, "devise": "USD", "lignes": lignes}).status_code == 400, lignes
    assert achat.post("/api/deliveries", {"num_frs": 17, "devise": "USD",                       # a client
                                          "lignes": [{"num_mat": 1, "qte": 1, "prix_unitaire": 1}]}).status_code == 400


def test_purchasing_access_by_role(login_as):
    assert login_as("COMPTABLE").get("/api/deliveries").status_code == 200
    assert login_as("COMPTABLE").post("/api/deliveries", {}).status_code == 403
    assert login_as("VENTE").post("/api/suppliers", {}).status_code == 403
    assert login_as("VENTE").get("/api/suppliers/directory").status_code == 403


# ---------------------------------------------------------------------------
# Production
# ---------------------------------------------------------------------------
def _open_order(login_as):
    vente = login_as("VENTE")
    client = vente.post("/api/clients", {"prenom": "Prod", "nom": f"Test {secrets.token_hex(2)}"}).get_json()["num_client"]
    return vente.post("/api/orders", {"num_client": client, "lignes": [{"num_prd": 5, "qte": 3}]}).get_json()["num_cmd"]


def test_production_recorded_from_the_interface(login_as):
    cmd = _open_order(login_as)
    prod = login_as("PRODUCTION")
    lk = prod.get("/api/production/lookups").get_json()
    assert any(c["num_cmd"] == cmd for c in lk["commandes"])
    before = stock_of(1)
    r = prod.post("/api/production", {"num_cmd": cmd, "num_prd": 5, "qte": 3, "date": TODAY,
                                      "matieres": [{"num_mat": 1, "qte": "4.5"}], "employes": [{"num_emp": 5, "qte": 3}]})
    assert r.status_code == 201, r.get_json()
    assert stock_of(1) == pytest.approx(before - 4.5)
    assert db_one("SELECT statut FROM commande WHERE num_cmd = %s", (cmd,))["statut"] == "EN_PRODUCTION"


def test_production_rules(login_as):
    prod = login_as("PRODUCTION")
    r = prod.post("/api/production", {"num_prd": 5, "qte": 1, "matieres": [{"num_mat": 12, "qte": 99999}]})
    assert r.status_code == 400 and "stock" in r.get_json()["error"]
    r = prod.post("/api/production", {"num_prd": 5, "qte": 1, "employes": [{"num_emp": 5, "qte": 2}]})
    assert r.status_code == 400 and "exceed" in r.get_json()["error"]
    assert prod.post("/api/production", {"num_prd": 5, "qte": 0}).status_code == 400
    assert login_as("VENTE").post("/api/production", {"num_prd": 5, "qte": 1}).status_code == 403


# ---------------------------------------------------------------------------
# Bank operations
# ---------------------------------------------------------------------------
def test_salaries_paid_once_per_month(login_as):
    compta = login_as("COMPTABLE")
    month = f"{secrets.randbelow(60) + 2035}-{secrets.randbelow(12) + 1:02d}"
    preview = compta.get(f"/api/bank/salaries/preview?mois={month}").get_json()
    to_pay = [e for e in preview["employes"] if e["etat"] == "A_PAYER"]
    assert to_pay and any(e["etat"] == "SANS_COMPTE" for e in preview["employes"])
    r = compta.post("/api/bank/salaries", {"mois": month, "date": TODAY})
    assert r.status_code == 200 and r.get_json()["virements"] == len(to_pay)
    assert compta.post("/api/bank/salaries", {"mois": month, "date": TODAY}).get_json()["virements"] == 0
    assert compta.get(f"/api/bank/salaries/preview?mois={month}").get_json()["employes"][0]["etat"] in ("DEJA_PAYE", "SANS_COMPTE")
    assert compta.post("/api/bank/salaries", {"mois": "2026-13", "date": TODAY}).status_code == 400


def test_deposit_and_supplier_payment(login_as):
    compta = login_as("COMPTABLE")
    r = compta.post("/api/bank/deposit", {"id_brh": 1, "date": TODAY})
    assert r.status_code == 200
    assert compta.get("/api/bank/lookups").get_json()["caisse"] == []      # everything deposited
    r = compta.post("/api/bank/supplier-payment", {"num_frs": 13, "montant": "100", "devise": "USD", "mode": "VIREMENT",
                                                   "id_brh": 1, "num_emp": 10, "date": TODAY, "description": "pytest"})
    assert r.status_code == 201, r.get_json()
    assert compta.post("/api/bank/supplier-payment", {"num_frs": 13, "montant": "100", "devise": "USD",
                                                      "mode": "VIREMENT", "num_emp": 10}).status_code == 400   # no branch
    assert compta.post("/api/bank/supplier-payment", {"num_frs": 13, "montant": "50", "devise": "USD",
                                                      "mode": "ESPECES", "num_emp": 10}).status_code == 201


# ---------------------------------------------------------------------------
# Reference lists
# ---------------------------------------------------------------------------
def test_reference_lists(admin, login_as):
    lists = {lst["type"]: lst for lst in admin.get("/api/admin/references").get_json()}
    assert {"categorie", "couleur", "banque", "branche", "ville", "argent"} <= set(lists)
    name = f"Turquoise{secrets.token_hex(1)}"
    r = admin.post("/api/references/couleur", {"nom": name})
    assert r.status_code == 201
    cid = r.get_json()["id"]
    assert admin.patch(f"/api/references/couleur/{cid}", {"nom": name + "X"}).status_code == 200
    assert admin.client.delete(f"/api/references/couleur/{cid}", headers={"X-CSRF-Token": admin.csrf}).status_code == 200
    r = admin.client.delete("/api/references/couleur/1", headers={"X-CSRF-Token": admin.csrf})      # used by products
    assert r.status_code == 400
    assert admin.patch("/api/references/departement/3", {"nom": "Commercial"}).status_code == 400   # Sales
    assert admin.post("/api/references/utilisateur", {"nom": "x"}).status_code == 400
    r = admin.post("/api/references/branche", {"nom": f"Agence {secrets.token_hex(2)}", "extra": "06123456", "parent": 1})
    assert r.status_code == 201


def test_reference_permissions(login_as):
    achat = login_as("ACHAT")
    assert achat.post("/api/references/marque", {"nom": f"Marque {secrets.token_hex(2)}"}).status_code == 201
    assert achat.post("/api/references/couleur", {"nom": "Interdit"}).status_code == 403
    assert achat.patch("/api/references/marque/1", {"nom": "x"}).status_code == 403
    assert login_as("DIRECTION").get("/api/admin/references").status_code == 403


# ---------------------------------------------------------------------------
# Invoice printing
# ---------------------------------------------------------------------------
def test_invoice_print_page(login_as):
    vente = login_as("VENTE")
    r = vente.get("/factures/1/imprimer")
    html = r.get_data(as_text=True)
    assert r.status_code == 200 and "INVOICE" in html
    assert "Customer copy" in html and "Company copy" in html
    assert "F-1" in html and "Fatima Ali" in html
    assert vente.get("/factures/999999/imprimer").status_code == 404
    assert login_as("PRODUCTION").get("/factures/1/imprimer").status_code == 403
    anonymous = flask_app.test_client().get("/factures/1/imprimer")
    assert anonymous.status_code == 302 and anonymous.headers["Location"].endswith("/login")


def test_invoice_print_escapes_user_data(login_as):
    vente = login_as("VENTE")
    client = vente.post("/api/clients", {"prenom": "<script>x</script>", "nom": "Test"}).get_json()["num_client"]
    cmd = vente.post("/api/orders", {"num_client": client, "lignes": [{"num_prd": 5, "qte": 1}]}).get_json()["num_cmd"]
    facture = vente.post(f"/api/orders/{cmd}/invoice", {"devise": "USD"}).get_json()["num_facture"]
    html = vente.get(f"/factures/{facture}/imprimer").get_data(as_text=True)
    assert "<script>x</script>" not in html and "&lt;script&gt;x&lt;/script&gt;" in html
