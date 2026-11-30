"""
Data entry: clients, catalogue, orders, invoicing.

Every write goes through a stored procedure, so the database rules (triggers,
constraints) apply exactly as for any other client of the database, and the
application's MySQL account needs no direct write access to these tables.
"""
import datetime
import json
import re

from flask import Blueprint, g, jsonify, request

from auth import PERMISSIONS, STATUS_BY_ROLE, require
from db import one, query

bp = Blueprint("entry", __name__)


class InvalidInput(Exception):
    pass


@bp.errorhandler(InvalidInput)
def invalid_input(err):
    return jsonify(error=str(err)), 400


# ---------------------------------------------------------------------------
# Input helpers
# ---------------------------------------------------------------------------
def body():
    data = request.get_json(silent=True)
    if not isinstance(data, dict):
        raise InvalidInput("Invalid request")
    return data


def text(data, key, label, required=True, max_len=255):
    value = data.get(key)
    value = "" if value is None else str(value).strip()
    if required and not value:
        raise InvalidInput(f"{label}: required field.")
    if len(value) > max_len:
        raise InvalidInput(f"{label}: {max_len} characters maximum.")
    return value or None


def integer(data, key, label, required=True, minimum=None):
    value = data.get(key)
    if value in (None, ""):
        if required:
            raise InvalidInput(f"{label}: required field.")
        return None
    try:
        number = int(value)
    except (TypeError, ValueError):
        raise InvalidInput(f"{label}: a whole number is expected.") from None
    if minimum is not None and number < minimum:
        raise InvalidInput(f"{label}: must be at least {minimum}.")
    return number


def decimal_value(data, key, label, required=True, positive=False):
    value = data.get(key)
    if value in (None, ""):
        if required:
            raise InvalidInput(f"{label}: required field.")
        return None
    try:
        number = float(str(value).replace(",", "."))
    except ValueError:
        raise InvalidInput(f"{label}: a number is expected.") from None
    if number < 0 or (positive and number == 0):
        raise InvalidInput(f"{label}: must be {'greater than 0' if positive else 'positive'}.")
    return number


def date_value(data, key, label):
    value = data.get(key)
    if not value:
        return datetime.date.today().isoformat()
    try:
        return datetime.date.fromisoformat(str(value)).isoformat()
    except ValueError:
        raise InvalidInput(f"{label}: invalid date (YYYY-MM-DD).") from None


def phone(data, key="phone"):
    value = text(data, key, "Phone", required=False, max_len=20)
    if value:
        value = re.sub(r"[\s.\-()]", "", value)
    return value


def call(sql, params, out=None):
    """CALL a procedure; returns the value of its OUT variable."""
    query(sql, params)
    if out:
        return one(f"SELECT {out} AS v")["v"]
    return None


def has(section):
    return g.user["role"] in PERMISSIONS[section]


# ---------------------------------------------------------------------------
# Catalogue
# ---------------------------------------------------------------------------
@bp.get("/api/lookups/catalogue")
@require("catalogue")
def catalogue_lookups():
    return jsonify(
        modeles=query("SELECT num_mod AS id, nom_mod AS nom, remq_mod AS remarque FROM modele ORDER BY nom_mod"),
        groupes=query("SELECT num_grp AS id, nom_grp AS nom FROM groupe_age ORDER BY num_grp"),
        categories=query("SELECT num_catg AS id, nom_catg AS nom FROM categorie ORDER BY nom_catg"),
        couleurs=query("SELECT num_coul AS id, nom_coul AS nom FROM couleur ORDER BY nom_coul"),
        devises=query("SELECT code_arg AS code, desc_arg AS nom FROM argent ORDER BY id_arg"),
    )


@bp.get("/api/products")
@require("catalogue")
def products():
    return jsonify(query(
        "SELECT p.num_prd, p.nom_prd, p.num_mod, p.num_grp, p.num_catg, p.num_coul, p.prix_unitaire, p.actif, "
        "       v.nom_mod, v.nom_grp, v.nom_catg, v.nom_coul, "
        "       (SELECT COALESCE(SUM(cp.qte), 0) FROM commande_produit cp WHERE cp.num_prd = p.num_prd) AS qte_commandee "
        "FROM produit p JOIN v_produit v ON v.num_prd = p.num_prd "
        "ORDER BY p.actif DESC, v.nom_catg, p.nom_prd"
    ))


def _product_fields(data):
    return (
        text(data, "nom_prd", "Product name", max_len=40),
        integer(data, "num_mod", "Model"),
        integer(data, "num_grp", "Age group"),
        integer(data, "num_catg", "Category"),
        integer(data, "num_coul", "Colour"),
        decimal_value(data, "prix_unitaire", "Price"),
    )


@bp.post("/api/products")
@require("produits_edit")
def create_product():
    num = call("CALL sp_ajouter_produit(%s, %s, %s, %s, %s, %s, @num_prd)", _product_fields(body()), "@num_prd")
    return jsonify(num_prd=num), 201


@bp.patch("/api/products/<int:num>")
@require("produits_edit")
def update_product(num):
    current = one("SELECT nom_prd, num_mod, num_grp, num_catg, num_coul, prix_unitaire, actif "
                  "FROM produit WHERE num_prd = %s", (num,))
    if not current:
        return jsonify(error="Product not found"), 404
    data = {**current, **body()}
    call("CALL sp_modifier_produit(%s, %s, %s, %s, %s, %s, %s, %s)",
         (num, *_product_fields(data), bool(data.get("actif"))))
    return jsonify(ok=True)


@bp.post("/api/models")
@require("produits_edit")
def create_model():
    data = body()
    num = call("CALL sp_ajouter_modele(%s, %s, @num_mod)",
               (text(data, "nom", "Model name", max_len=30),
                text(data, "remarque", "Remark", required=False, max_len=100)), "@num_mod")
    return jsonify(id=num), 201


# ---------------------------------------------------------------------------
# Clients
# ---------------------------------------------------------------------------
@bp.get("/api/clients/directory")
@require(None)
def client_directory():
    if not (has("tiers") or has("commandes")):
        return jsonify(error="Access denied for your role"), 403
    return jsonify(query(
        "SELECT c.num_client, p.prenom_pers, p.nom_pers, CONCAT(p.prenom_pers, ' ', p.nom_pers) AS nom_complet, "
        "       p.phone_pers, p.email_pers, p.num_rue, a.num_vil, a.nom_vil, a.adresse_complete, "
        "       (SELECT COUNT(*) FROM commande cm WHERE cm.num_client = c.num_client) AS nb_commandes "
        "FROM client c JOIN personne p ON p.num_pers = c.num_client "
        "LEFT JOIN v_adresse a ON a.num_rue = p.num_rue "
        "ORDER BY p.nom_pers, p.prenom_pers"
    ))


@bp.get("/api/lookups/adresses")
@require(None)
def address_lookups():
    # used by the client, employee and supplier forms
    if not (has("clients_edit") or has("rh_edit") or has("achat_edit")):
        return jsonify(error="Access denied for your role"), 403
    return jsonify(
        villes=query(
            "SELECT v.num_vil AS id, v.nom_vil AS nom, pr.nom_prov AS province, pa.nom_pays AS pays "
            "FROM ville v JOIN province pr ON pr.num_prov = v.num_prov JOIN pays pa ON pa.num_pays = pr.num_pays "
            "ORDER BY pa.num_pays, pr.nom_prov, v.nom_vil"),
        rues=query("SELECT num_rue AS id, nom_rue AS nom, num_vil FROM rue ORDER BY nom_rue"),
    )


def _client_fields(data):
    num_rue = integer(data, "num_rue", "Street", required=False)
    new_street = text(data, "nouvelle_rue", "New street", required=False, max_len=50)
    if new_street:
        num_vil = integer(data, "num_vil", "City")
        num_rue = call("CALL sp_ajouter_rue(%s, %s, @num_rue)", (new_street, num_vil), "@num_rue")
    return (
        text(data, "prenom", "First name", max_len=25),
        text(data, "nom", "Last name", max_len=25),
        phone(data),
        text(data, "email", "Email", required=False, max_len=50),
        num_rue,
    )


@bp.post("/api/clients")
@require("clients_edit")
def create_client():
    num = call("CALL sp_ajouter_client(%s, %s, %s, %s, %s, @num_client)", _client_fields(body()), "@num_client")
    return jsonify(num_client=num), 201


@bp.patch("/api/clients/<int:num>")
@require("clients_edit")
def update_client(num):
    call("CALL sp_modifier_client(%s, %s, %s, %s, %s, %s)", (num, *_client_fields(body())))
    return jsonify(ok=True)


@bp.get("/api/suppliers/list")
@require(None)
def supplier_list():
    if not (has("achat_edit") or has("commandes")):
        return jsonify(error="Access denied for your role"), 403
    return jsonify(query("SELECT num_frs, COALESCE(raison_sociale, CONCAT('Fournisseur ', num_frs)) AS nom "
                         "FROM fournisseur ORDER BY nom"))


# ---------------------------------------------------------------------------
# Orders
# ---------------------------------------------------------------------------
@bp.post("/api/orders")
@require("commandes_edit")
def create_order():
    data = body()
    lines = data.get("lignes")
    if not isinstance(lines, list) or not lines:
        raise InvalidInput("Add at least one product to the order.")
    clean = []
    for i, line in enumerate(lines, 1):
        if not isinstance(line, dict):
            raise InvalidInput(f"Line {i} is invalid.")
        clean.append({
            "num_prd": integer(line, "num_prd", f"Line {i} - product"),
            "qte": integer(line, "qte", f"Line {i} - quantity", minimum=1),
            "caracteristiques": text(line, "caracteristiques", f"Line {i} - characteristics",
                                     required=False, max_len=255),
        })
    num = call("CALL sp_creer_commande_complete(%s, %s, %s, %s, @num_cmd)",
               (integer(data, "num_client", "Customer"), date_value(data, "date", "Date"),
                text(data, "remarque", "Remark", required=False), json.dumps(clean)), "@num_cmd")
    return jsonify(num_cmd=num), 201


@bp.post("/api/orders/<int:num>/lines")
@require("commandes_edit")
def add_order_line(num):
    data = body()
    if not one("SELECT 1 AS x FROM commande WHERE num_cmd = %s", (num,)):
        return jsonify(error="Order not found"), 404
    if one("SELECT 1 AS x FROM facture WHERE num_cmd = %s", (num,)):
        raise InvalidInput("This order is already invoiced.")
    call("CALL sp_ajouter_produit_commande(%s, %s, %s, %s)",
         (num, integer(data, "num_prd", "Product"), integer(data, "qte", "Quantity", minimum=1),
          text(data, "caracteristiques", "Characteristics", required=False)))
    return jsonify(ok=True), 201


@bp.delete("/api/orders/<int:num>/lines/<int:num_prd>")
@require("commandes_edit")
def remove_order_line(num, num_prd):
    call("CALL sp_retirer_produit_commande(%s, %s)", (num, num_prd))
    return jsonify(ok=True)


@bp.post("/api/orders/<int:num>/status")
@require("statut_commande")
def change_order_status(num):
    statut = text(body(), "statut", "Status", max_len=20)
    if statut not in STATUS_BY_ROLE.get(g.user["role"], set()):
        return jsonify(error="Your role does not allow giving this status to an order."), 403
    call("CALL sp_changer_statut_commande(%s, %s)", (num, statut))
    return jsonify(ok=True)


@bp.post("/api/orders/<int:num>/supplier")
@require("achat_edit")
def assign_supplier(num):
    call("CALL sp_affecter_fournisseur(%s, %s)", (num, integer(body(), "num_frs", "Supplier", required=False)))
    return jsonify(ok=True)


@bp.post("/api/orders/<int:num>/invoice")
@require("facturer")
def invoice_order(num):
    data = body()
    devise = text(data, "devise", "Currency", max_len=3).upper()
    taux = 1.0 if devise == "USD" else decimal_value(data, "taux_usd", f"Rate ({devise} for 1 USD)", positive=True)
    # The invoice is issued by the user's own employee record when it belongs to the sales department
    seller = None
    if g.user["num_emp"]:
        row = one("SELECT e.num_emp FROM employe e JOIN departement d ON d.id_dept = e.id_dept "
                  "WHERE e.num_emp = %s AND d.nom_dept = 'Sales'", (g.user["num_emp"],))
        seller = row["num_emp"] if row else None
    num_facture = call("CALL sp_facturer_commande(%s, %s, %s, %s, %s, @num_facture)",
                       (num, devise, taux, seller, date_value(data, "date", "Date")), "@num_facture")
    return jsonify(num_facture=num_facture), 201
