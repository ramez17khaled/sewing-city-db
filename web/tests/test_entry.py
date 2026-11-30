"""Data entry: clients, catalogue, orders, invoicing - and who may do what."""
import datetime
import decimal
import secrets

import pytest
from conftest import PASSWORD, Session, flask_app, make_user

from db import one, query

TODAY = datetime.date.today().isoformat()


def db_one(sql, params=None):
    with flask_app.app_context():
        return one(sql, params)


def active_products(n=3):
    with flask_app.app_context():
        return query("SELECT num_prd, prix_unitaire FROM produit WHERE actif ORDER BY num_prd LIMIT %s", (n,))


def new_client(s):
    r = s.post("/api/clients", {"prenom": "Test", "nom": f"Client {secrets.token_hex(2)}",
                                "phone": "71 123 456", "num_vil": 1, "nouvelle_rue": "Test Street"})
    assert r.status_code == 201, r.get_json()
    return r.get_json()["num_client"]


def new_order(s, client, lines):
    r = s.post("/api/orders", {"num_client": client, "date": TODAY, "remarque": "pytest", "lignes": lines})
    assert r.status_code == 201, r.get_json()
    return r.get_json()["num_cmd"]


# ---------------------------------------------------------------------------
# Full sales flow
# ---------------------------------------------------------------------------
def test_sales_flow_client_order_invoice_payment(login_as):
    vente = login_as("VENTE")
    client = new_client(vente)
    row = db_one("SELECT p.phone_pers, a.nom_vil FROM personne p JOIN v_adresse a ON a.num_rue = p.num_rue "
                 "WHERE p.num_pers = %s", (client,))
    assert row["phone_pers"] == "71123456" and row["nom_vil"] == "Halba"

    p1, p2, p3 = active_products(3)
    cmd = new_order(vente, client, [
        {"num_prd": p1["num_prd"], "qte": 2, "caracteristiques": "Taille M"},
        {"num_prd": p2["num_prd"], "qte": 1},
    ])
    assert vente.post(f"/api/orders/{cmd}/lines", {"num_prd": p3["num_prd"], "qte": 1}).status_code == 201
    assert vente.client.delete(f"/api/orders/{cmd}/lines/{p3['num_prd']}",
                               headers={"X-CSRF-Token": vente.csrf}).status_code == 200
    detail = vente.get(f"/api/orders/{cmd}").get_json()
    assert detail["commande"]["statut"] == "EN_ATTENTE" and len(detail["lignes"]) == 2

    r = vente.post(f"/api/orders/{cmd}/invoice", {"devise": "USD", "date": TODAY})
    assert r.status_code == 201, r.get_json()
    facture = r.get_json()["num_facture"]
    expected = 2 * float(p1["prix_unitaire"]) + float(p2["prix_unitaire"])
    situation = vente.get(f"/api/invoices/{facture}").get_json()["facture"]
    assert situation["total"] == pytest.approx(expected) and situation["statut_paiement"] == "IMPAYEE"
    assert vente.get(f"/api/orders/{cmd}").get_json()["commande"]["statut"] == "LIVREE"

    compta = login_as("COMPTABLE")
    r = compta.post(f"/api/invoices/{facture}/payments",
                    {"montant": expected, "devise": "USD", "mode": "CHEQUE", "num_emp": 10, "date": TODAY})
    assert r.status_code == 201
    assert r.get_json()["facture"]["statut_paiement"] == "PAYEE"


def test_invoiced_order_is_locked(login_as):
    vente = login_as("VENTE")
    p1, p2 = active_products(2)
    cmd = new_order(vente, new_client(vente), [{"num_prd": p1["num_prd"], "qte": 1}, {"num_prd": p2["num_prd"], "qte": 1}])
    assert vente.post(f"/api/orders/{cmd}/invoice", {"devise": "USD"}).status_code == 201
    assert vente.post(f"/api/orders/{cmd}/invoice", {"devise": "USD"}).status_code == 400   # twice
    assert vente.post(f"/api/orders/{cmd}/lines", {"num_prd": p1["num_prd"], "qte": 1}).status_code == 400
    r = vente.client.delete(f"/api/orders/{cmd}/lines/{p1['num_prd']}", headers={"X-CSRF-Token": vente.csrf})
    assert r.status_code == 400
    assert vente.post(f"/api/orders/{cmd}/status", {"statut": "ANNULEE"}).status_code == 400


def test_lbp_invoice_needs_an_exchange_rate(login_as):
    vente = login_as("VENTE")
    (p1,) = active_products(1)
    cmd = new_order(vente, new_client(vente), [{"num_prd": p1["num_prd"], "qte": 3}])
    assert vente.post(f"/api/orders/{cmd}/invoice", {"devise": "LBP"}).status_code == 400
    r = vente.post(f"/api/orders/{cmd}/invoice", {"devise": "LBP", "taux_usd": 89500})
    assert r.status_code == 201
    total = vente.get(f"/api/invoices/{r.get_json()['num_facture']}").get_json()["facture"]["total"]
    assert total == pytest.approx(3 * round(float(p1["prix_unitaire"]) * 89500, 2))


def test_invoice_records_the_seller_from_the_users_employee_record():
    # a sales employee without an account yet (the web account may not create employees)
    with flask_app.app_context():
        row = one("SELECT e.num_emp FROM employe e JOIN departement d ON d.id_dept = e.id_dept "
                  "LEFT JOIN utilisateur u ON u.num_emp = e.num_emp "
                  "WHERE d.nom_dept = 'Sales' AND u.id_utilisateur IS NULL ORDER BY e.num_emp LIMIT 1")
    if not row:
        pytest.skip("every sales employee already has an account")
    emp = row["num_emp"]
    login = make_user("VENTE", num_emp=emp)
    s = Session()
    s.login(login, PASSWORD)
    (p1,) = active_products(1)
    cmd = new_order(s, new_client(s), [{"num_prd": p1["num_prd"], "qte": 1}])
    facture = s.post(f"/api/orders/{cmd}/invoice", {"devise": "USD"}).get_json()["num_facture"]
    assert db_one("SELECT num_emp_vendeur FROM facture WHERE num_facture = %s", (facture,))["num_emp_vendeur"] == emp


# ---------------------------------------------------------------------------
# Validation
# ---------------------------------------------------------------------------
def test_order_validation(login_as):
    vente = login_as("VENTE")
    client = new_client(vente)
    (p1,) = active_products(1)
    cases = [
        {"num_client": client, "lignes": []},
        {"num_client": client, "lignes": [{"num_prd": p1["num_prd"], "qte": 0}]},
        {"num_client": client, "lignes": [{"num_prd": p1["num_prd"], "qte": "abc"}]},
        {"lignes": [{"num_prd": p1["num_prd"], "qte": 1}]},
        {"num_client": client, "date": "31/12/2026", "lignes": [{"num_prd": p1["num_prd"], "qte": 1}]},
        {"num_client": client, "lignes": [{"num_prd": p1["num_prd"], "qte": 1}, {"num_prd": p1["num_prd"], "qte": 2}]},
        {"num_client": 1, "lignes": [{"num_prd": p1["num_prd"], "qte": 1}]},   # an employee, not a client
        {"num_client": client, "lignes": [{"num_prd": 15, "qte": 1}]},         # inactive product
    ]
    for case in cases:
        r = vente.post("/api/orders", case)
        assert r.status_code == 400, (case, r.get_json())
        assert r.get_json()["error"]


def test_client_validation_and_update(login_as):
    vente = login_as("VENTE")
    assert vente.post("/api/clients", {"prenom": "", "nom": "X"}).status_code == 400
    assert vente.post("/api/clients", {"prenom": "A", "nom": "B", "email": "not-an-email"}).status_code == 400
    assert vente.post("/api/clients", {"prenom": "A", "nom": "B", "phone": "abc"}).status_code == 400
    client = new_client(vente)
    r = vente.patch(f"/api/clients/{client}", {"prenom": "Rima", "nom": "Saad", "phone": "70000001",
                                               "email": f"rima.{secrets.token_hex(2)}@mail.example", "num_rue": 2})
    assert r.status_code == 200
    row = db_one("SELECT prenom_pers, num_rue FROM personne WHERE num_pers = %s", (client,))
    assert row["prenom_pers"] == "Rima" and row["num_rue"] == 2
    assert vente.patch("/api/clients/1", {"prenom": "X", "nom": "Y"}).status_code == 400   # employee


def test_product_create_edit_deactivate(login_as):
    vente = login_as("VENTE")
    lk = vente.get("/api/lookups/catalogue").get_json()
    base = {"nom_prd": f"Robe test {secrets.token_hex(2)}", "num_mod": lk["modeles"][0]["id"],
            "num_grp": lk["groupes"][0]["id"], "num_catg": lk["categories"][0]["id"],
            "num_coul": lk["couleurs"][0]["id"], "prix_unitaire": "49,90"}
    r = vente.post("/api/products", base)
    assert r.status_code == 201
    num = r.get_json()["num_prd"]
    assert db_one("SELECT prix_unitaire FROM produit WHERE num_prd = %s", (num,))["prix_unitaire"] == decimal.Decimal("49.90")
    assert vente.post("/api/products", {**base, "prix_unitaire": -1}).status_code == 400
    assert vente.post("/api/products", {**base, "nom_prd": ""}).status_code == 400
    assert vente.post("/api/products", base).status_code == 400   # duplicate
    assert vente.patch(f"/api/products/{num}", {"prix_unitaire": 55, "actif": False}).status_code == 200
    row = db_one("SELECT prix_unitaire, actif FROM produit WHERE num_prd = %s", (num,))
    assert row["prix_unitaire"] == 55 and row["actif"] == 0
    r = vente.post("/api/orders", {"num_client": new_client(vente), "lignes": [{"num_prd": num, "qte": 1}]})
    assert r.status_code == 400 and "no longer active" in r.get_json()["error"]
    r = vente.post("/api/models", {"nom": f"Model {secrets.token_hex(2)}", "remarque": "test"})
    assert r.status_code == 201


# ---------------------------------------------------------------------------
# Who may do what
# ---------------------------------------------------------------------------
@pytest.mark.parametrize("role", ["DIRECTION", "PRODUCTION", "ACHAT", "COMPTABLE"])
def test_only_sales_create_clients_orders_products(login_as, role):
    s = login_as(role)
    (p1,) = active_products(1)
    assert s.post("/api/clients", {"prenom": "A", "nom": "B"}).status_code == 403
    assert s.post("/api/orders", {"num_client": 17, "lignes": [{"num_prd": p1["num_prd"], "qte": 1}]}).status_code == 403
    assert s.post("/api/products", {"nom_prd": "X"}).status_code == 403


def test_production_moves_orders_through_the_workshop_only(login_as):
    vente = login_as("VENTE")
    (p1,) = active_products(1)
    cmd = new_order(vente, new_client(vente), [{"num_prd": p1["num_prd"], "qte": 1}])
    prod = login_as("PRODUCTION")
    assert prod.post(f"/api/orders/{cmd}/status", {"statut": "EN_PRODUCTION"}).status_code == 200
    assert prod.post(f"/api/orders/{cmd}/status", {"statut": "PRETE"}).status_code == 200
    assert prod.post(f"/api/orders/{cmd}/status", {"statut": "ANNULEE"}).status_code == 403
    assert prod.post(f"/api/orders/{cmd}/status", {"statut": "LIVREE"}).status_code == 403
    assert vente.post(f"/api/orders/{cmd}/status", {"statut": "LIVREE"}).status_code == 403   # only by invoicing
    assert login_as("DIRECTION").post(f"/api/orders/{cmd}/status", {"statut": "PRETE"}).status_code == 403
    assert db_one("SELECT statut FROM commande WHERE num_cmd = %s", (cmd,))["statut"] == "PRETE"


def test_purchasing_assigns_the_supplier(login_as):
    vente = login_as("VENTE")
    (p1,) = active_products(1)
    cmd = new_order(vente, new_client(vente), [{"num_prd": p1["num_prd"], "qte": 1}])
    assert vente.post(f"/api/orders/{cmd}/supplier", {"num_frs": 13}).status_code == 403
    achat = login_as("ACHAT")
    suppliers = achat.get("/api/suppliers/list").get_json()
    assert any(s["num_frs"] == 13 for s in suppliers)
    assert achat.post(f"/api/orders/{cmd}/supplier", {"num_frs": 13}).status_code == 200
    assert achat.get(f"/api/orders/{cmd}").get_json()["commande"]["fournisseur"] == "Akkar Fabrics SARL"
    assert achat.post(f"/api/orders/{cmd}/supplier", {"num_frs": 17}).status_code == 400   # a client


def test_who_can_invoice(login_as):
    vente = login_as("VENTE")
    (p1,) = active_products(1)
    for role, status in (("PRODUCTION", 403), ("DIRECTION", 403), ("ACHAT", 403), ("COMPTABLE", 201)):
        cmd = new_order(vente, new_client(vente), [{"num_prd": p1["num_prd"], "qte": 1}])
        assert login_as(role).post(f"/api/orders/{cmd}/invoice", {"devise": "USD"}).status_code == status, role


def test_everyone_reads_the_catalogue(login_as):
    for role in ("PRODUCTION", "DIRECTION", "COMPTABLE"):
        s = login_as(role)
        assert s.get("/api/products").status_code == 200
        assert s.get("/api/lookups/catalogue").status_code == 200
    assert login_as("PRODUCTION").get("/api/lookups/adresses").status_code == 403
    assert login_as("COMPTABLE").get("/api/clients/directory").status_code == 200
    assert login_as("PRODUCTION").get("/api/clients/directory").status_code == 200   # sees who ordered
