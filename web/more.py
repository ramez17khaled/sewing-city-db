"""
Human resources, "Mon espace", purchasing, production, bank operations,
reference lists and invoice printing.

Same principles as entry.py: every write goes through a stored procedure
(business rules enforced by the database) and every route checks the role.
"""
import json

from flask import Blueprint, g, jsonify, redirect, render_template, request

from auth import PERMISSIONS, require
from db import one, query
from entry import (InvalidInput, _client_fields, body, call, date_value, decimal_value, has, integer, text)

bp = Blueprint("more", __name__)


@bp.errorhandler(InvalidInput)
def invalid_input(err):
    return jsonify(error=str(err)), 400


def mask_account(number):
    if not number:
        return None
    return "•••• " + number[-4:] if len(number) > 4 else number


def json_lines(lines, fields, label="Line"):
    """Validates a list of JSON lines: fields = [(key, label, kind), ...]."""
    if not isinstance(lines, list) or not lines:
        raise InvalidInput("Add at least one line.")
    clean = []
    for i, line in enumerate(lines, 1):
        if not isinstance(line, dict):
            raise InvalidInput(f"{label} {i} is invalid.")
        row = {}
        for key, name, kind in fields:
            if kind == "int":
                row[key] = integer(line, key, f"{label} {i} - {name}", minimum=1)
            else:
                row[key] = decimal_value(line, key, f"{label} {i} - {name}", positive=(kind == "qty"))
        clean.append(row)
    return json.dumps(clean)


# ---------------------------------------------------------------------------
# Human resources
# ---------------------------------------------------------------------------
@bp.get("/api/lookups/rh")
@require(None)
def hr_lookups():
    if not (has("rh") or has("banque_edit") or has("production_edit")):
        return jsonify(error="Access denied for your role"), 403
    return jsonify(
        departements=query("SELECT id_dept AS id, nom_dept AS nom FROM departement ORDER BY nom_dept"),
        specialisations=query("SELECT num_spec AS id, nom_spec AS nom FROM specialisation ORDER BY nom_spec"),
        branches=query("SELECT br.id_brh AS id, CONCAT(b.nom_bq, ' - ', br.nom_brh) AS nom "
                       "FROM branche br JOIN banque b ON b.id_bq = br.id_bq ORDER BY b.nom_bq, br.nom_brh"),
        devises=query("SELECT code_arg AS code, desc_arg AS nom FROM argent ORDER BY id_arg"),
    )


@bp.get("/api/hr/employees")
@require("rh")
def hr_employees():
    return jsonify(query(
        "SELECT e.num_emp, p.prenom_pers, p.nom_pers, CONCAT(p.prenom_pers, ' ', p.nom_pers) AS nom_complet, "
        "       p.phone_pers, p.email_pers, p.num_rue, a.num_vil, a.adresse_complete, "
        "       e.prenom_pere_emp, e.datenais_emp, TIMESTAMPDIFF(YEAR, e.datenais_emp, CURDATE()) AS age, e.date_embauche, "
        "       e.num_spec, s.nom_spec, e.id_dept, d.nom_dept, e.salaire_base, ar.code_arg AS devise, "
        "       e.id_brh, CONCAT(b.nom_bq, ' - ', br.nom_brh) AS banque, e.num_compte, e.actif, "
        "       u.login AS compte_web "
        "FROM employe e JOIN personne p ON p.num_pers = e.num_emp "
        "JOIN departement d ON d.id_dept = e.id_dept JOIN specialisation s ON s.num_spec = e.num_spec "
        "JOIN argent ar ON ar.id_arg = e.id_arg_salaire "
        "LEFT JOIN branche br ON br.id_brh = e.id_brh LEFT JOIN banque b ON b.id_bq = br.id_bq "
        "LEFT JOIN v_adresse a ON a.num_rue = p.num_rue LEFT JOIN utilisateur u ON u.num_emp = e.num_emp "
        "ORDER BY e.actif DESC, p.nom_pers, p.prenom_pers"
    ))


def _employee_fields(data):
    prenom, nom, phone_value, email, num_rue = _client_fields(data)
    id_brh = integer(data, "id_brh", "Bank branch", required=False)
    compte = text(data, "num_compte", "Account number", required=False, max_len=30)
    if bool(id_brh) != bool(compte):
        raise InvalidInput("Bank branch and account number go together (both, or neither for an employee paid in cash).")
    if not data.get("datenais_emp"):
        raise InvalidInput("Date of birth: required field.")
    return (prenom, nom, phone_value, email, num_rue,
            text(data, "prenom_pere_emp", "Father's first name", max_len=25),
            date_value(data, "datenais_emp", "Date of birth"),
            integer(data, "num_spec", "Specialty"),
            integer(data, "id_dept", "Department"),
            date_value(data, "date_embauche", "Hiring date"),
            decimal_value(data, "salaire_base", "Salary", positive=True),
            text(data, "devise", "Salary currency", max_len=3).upper(),
            id_brh, compte)


@bp.post("/api/hr/employees")
@require("rh_edit")
def hr_create_employee():
    num = call("CALL sp_ajouter_employe(%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, @num_emp)",
               _employee_fields(body()), "@num_emp")
    return jsonify(num_emp=num), 201


@bp.patch("/api/hr/employees/<int:num>")
@require("rh_edit")
def hr_update_employee(num):
    data = body()
    call("CALL sp_modifier_employe(%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)",
         (num, *_employee_fields(data), bool(data.get("actif", True))))
    return jsonify(ok=True)


# ---------------------------------------------------------------------------
# Mon espace (every employee: own salary, work, account)
# ---------------------------------------------------------------------------
@bp.get("/api/me/space")
@require("moi")
def my_space():
    u = g.user
    account = {"login": u["login"], "nom_affiche": u["nom_affiche"], "role": u["role"],
               "derniere_connexion": u["derniere_connexion"]}
    if not u["num_emp"]:
        return jsonify(compte=account, employe=None)
    emp = one(
        "SELECT e.num_emp, CONCAT(p.prenom_pers, ' ', p.nom_pers) AS nom_complet, p.phone_pers, p.email_pers, "
        "       a.adresse_complete, d.nom_dept, s.nom_spec, e.date_embauche, "
        "       TIMESTAMPDIFF(YEAR, e.date_embauche, CURDATE()) AS anciennete, e.salaire_base, "
        "       ar.code_arg AS devise, CONCAT(b.nom_bq, ' - ', br.nom_brh) AS banque, e.num_compte "
        "FROM employe e JOIN personne p ON p.num_pers = e.num_emp "
        "JOIN departement d ON d.id_dept = e.id_dept JOIN specialisation s ON s.num_spec = e.num_spec "
        "JOIN argent ar ON ar.id_arg = e.id_arg_salaire LEFT JOIN branche br ON br.id_brh = e.id_brh "
        "LEFT JOIN banque b ON b.id_bq = br.id_bq LEFT JOIN v_adresse a ON a.num_rue = p.num_rue "
        "WHERE e.num_emp = %s", (u["num_emp"],))
    if emp:
        emp["num_compte"] = mask_account(emp["num_compte"])
    return jsonify(
        compte=account, employe=emp,
        salaires=query("SELECT mois, montant, devise, date_trans, nom_bq, nom_brh FROM v_salaires_payes "
                       "WHERE num_emp = %s ORDER BY mois DESC LIMIT 36", (u["num_emp"],)),
        production=query(
            "SELECT pr.date_prod, pr.num_cmd, vp.nom_prd, vp.nom_coul, ep.qte "
            "FROM employe_production ep JOIN production pr ON pr.num_prod = ep.num_prod "
            "JOIN v_produit vp ON vp.num_prd = pr.num_prd WHERE ep.num_emp = %s "
            "ORDER BY pr.date_prod DESC, pr.num_prod DESC LIMIT 100", (u["num_emp"],)),
        production_mois=query(
            "SELECT DATE_FORMAT(pr.date_prod, '%%Y-%%m') AS mois, SUM(ep.qte) AS pieces "
            "FROM employe_production ep JOIN production pr ON pr.num_prod = ep.num_prod "
            "WHERE ep.num_emp = %s GROUP BY mois ORDER BY mois", (u["num_emp"],)),
        encaissements=query(
            "SELECT DATE_FORMAT(p.date_paie, '%%Y-%%m') AS mois, a.code_arg AS devise, COUNT(*) AS nb, "
            "       SUM(p.montant_paie) AS total FROM paiement p JOIN argent a ON a.id_arg = p.id_arg "
            "WHERE p.num_emp = %s AND p.num_facture IS NOT NULL GROUP BY mois, a.code_arg "
            "ORDER BY mois DESC LIMIT 24", (u["num_emp"],)),
    )


# ---------------------------------------------------------------------------
# Purchasing: suppliers, raw materials, deliveries
# ---------------------------------------------------------------------------
@bp.get("/api/suppliers/directory")
@require("achats")
def supplier_directory():
    return jsonify(query(
        "SELECT f.num_frs, f.raison_sociale, p.prenom_pers, p.nom_pers, "
        "       CONCAT(p.prenom_pers, ' ', p.nom_pers) AS contact, p.phone_pers, p.email_pers, "
        "       p.num_rue, a.num_vil, a.adresse_complete, "
        "       (SELECT COUNT(*) FROM bon_livraison bl WHERE bl.num_frs = f.num_frs) AS nb_livraisons, "
        "       (SELECT GROUP_CONCAT(CONCAT(FORMAT(s.reste_du, 2), ' ', s.devise) SEPARATOR ' · ') "
        "          FROM v_solde_fournisseur s WHERE s.num_frs = f.num_frs AND s.reste_du > 0) AS reste_du "
        "FROM fournisseur f JOIN personne p ON p.num_pers = f.num_frs "
        "LEFT JOIN v_adresse a ON a.num_rue = p.num_rue ORDER BY f.raison_sociale, p.nom_pers"
    ))


@bp.post("/api/suppliers")
@require("achat_edit")
def create_supplier():
    data = body()
    num = call("CALL sp_ajouter_fournisseur(%s, %s, %s, %s, %s, %s, @num_frs)",
               (*_client_fields(data), text(data, "raison_sociale", "Company name", max_len=60)), "@num_frs")
    return jsonify(num_frs=num), 201


@bp.patch("/api/suppliers/<int:num>")
@require("achat_edit")
def update_supplier(num):
    data = body()
    call("CALL sp_modifier_fournisseur(%s, %s, %s, %s, %s, %s, %s)",
         (num, *_client_fields(data), text(data, "raison_sociale", "Company name", max_len=60)))
    return jsonify(ok=True)


@bp.get("/api/lookups/matieres")
@require(None)
def material_lookups():
    if not (has("stock") or has("achats")):
        return jsonify(error="Access denied for your role"), 403
    return jsonify(
        marques=query("SELECT num_marq AS id, nom_marq AS nom FROM marque ORDER BY nom_marq"),
        unites=query("SELECT num_unitm AS id, CONCAT(desc_unitm, ' (', symbole, ')') AS nom, symbole "
                     "FROM unite_mesure ORDER BY desc_unitm"),
        matieres=query("SELECT m.num_mat AS id, m.nom_mat AS nom, m.desc_mat, m.num_marq, m.num_unitm, "
                       "m.seuil_alerte, s.stock, s.unite FROM matiere_premiere m "
                       "JOIN v_stock_matiere s ON s.num_mat = m.num_mat ORDER BY m.nom_mat"),
        devises=query("SELECT code_arg AS code FROM argent ORDER BY id_arg"),
    )


def _material_fields(data):
    return (text(data, "nom_mat", "Name", max_len=30), text(data, "desc_mat", "Description", required=False, max_len=100),
            integer(data, "num_marq", "Brand"), integer(data, "num_unitm", "Unit"),
            decimal_value(data, "seuil_alerte", "Re-order level", required=False) or 0)


@bp.post("/api/materials")
@require("achat_edit")
def create_material():
    num = call("CALL sp_ajouter_matiere(%s, %s, %s, %s, %s, @num_mat)", _material_fields(body()), "@num_mat")
    return jsonify(num_mat=num), 201


@bp.patch("/api/materials/<int:num>")
@require("achat_edit")
def update_material(num):
    call("CALL sp_modifier_matiere(%s, %s, %s, %s, %s, %s)", (num, *_material_fields(body())))
    return jsonify(ok=True)


@bp.get("/api/deliveries")
@require("achats")
def deliveries():
    return jsonify(query("SELECT * FROM v_achats_fournisseur ORDER BY date_bl DESC, num_bl DESC"))


@bp.get("/api/deliveries/<int:num>")
@require("achats")
def delivery_detail(num):
    head = one("SELECT bl.num_bl, bl.date_bl, bl.num_cmd, f.raison_sociale, a.code_arg AS devise, "
               "fn_nom_complet(bl.num_emp) AS recu_par FROM bon_livraison bl "
               "JOIN fournisseur f ON f.num_frs = bl.num_frs JOIN argent a ON a.id_arg = bl.id_arg "
               "WHERE bl.num_bl = %s", (num,))
    if not head:
        return jsonify(error="Delivery note not found"), 404
    return jsonify(livraison=head, lignes=query(
        "SELECT m.nom_mat, mq.nom_marq, l.qte, u.symbole AS unite, l.prix_unitaire, l.qte * l.prix_unitaire AS montant "
        "FROM bon_livraison_ligne l JOIN matiere_premiere m ON m.num_mat = l.num_mat "
        "JOIN marque mq ON mq.num_marq = m.num_marq JOIN unite_mesure u ON u.num_unitm = m.num_unitm "
        "WHERE l.num_bl = %s ORDER BY m.nom_mat", (num,)))


@bp.post("/api/deliveries")
@require("achat_edit")
def create_delivery():
    data = body()
    lines = json_lines(data.get("lignes"), [("num_mat", "raw material", "int"), ("qte", "quantity", "qty"),
                                            ("prix_unitaire", "price", "price")])
    num = call("CALL sp_enregistrer_livraison(%s, %s, %s, %s, %s, %s, @num_bl)",
               (integer(data, "num_frs", "Supplier"), date_value(data, "date", "Date"),
                text(data, "devise", "Currency", max_len=3).upper(),
                integer(data, "num_cmd", "Order", required=False), g.user["num_emp"], lines), "@num_bl")
    return jsonify(num_bl=num), 201


# ---------------------------------------------------------------------------
# Production
# ---------------------------------------------------------------------------
@bp.get("/api/production/lookups")
@require("production_edit")
def production_lookups():
    return jsonify(
        commandes=query(
            "SELECT c.num_cmd, fn_nom_complet(c.num_client) AS client, c.statut, cp.num_prd, p.nom_prd, cp.qte, "
            "       cp.caracteristiques FROM commande c JOIN commande_produit cp ON cp.num_cmd = c.num_cmd "
            "JOIN produit p ON p.num_prd = cp.num_prd "
            "WHERE c.statut IN ('EN_ATTENTE', 'EN_PRODUCTION', 'PRETE') ORDER BY c.num_cmd DESC, p.nom_prd"),
        produits=query("SELECT num_prd AS id, nom_prd AS nom FROM produit WHERE actif ORDER BY nom_prd"),
        matieres=query("SELECT num_mat AS id, nom_mat AS nom, stock, unite FROM v_stock_matiere ORDER BY nom_mat"),
        employes=query("SELECT e.num_emp AS id, CONCAT(p.prenom_pers, ' ', p.nom_pers) AS nom, s.nom_spec, d.nom_dept "
                       "FROM employe e JOIN personne p ON p.num_pers = e.num_emp "
                       "JOIN specialisation s ON s.num_spec = e.num_spec JOIN departement d ON d.id_dept = e.id_dept "
                       "WHERE e.actif ORDER BY d.nom_dept <> 'Production', p.nom_pers"),
    )


@bp.post("/api/production")
@require("production_edit")
def record_production():
    data = body()
    matieres = data.get("matieres") or []
    employes = data.get("employes") or []
    mat_json = json_lines(matieres, [("num_mat", "raw material", "int"), ("qte", "quantity", "qty")], "Material") \
        if matieres else "[]"
    emp_json = json_lines(employes, [("num_emp", "employee", "int"), ("qte", "pieces", "int")], "Employee") \
        if employes else "[]"
    num = call("CALL sp_enregistrer_production(%s, %s, %s, %s, %s, %s, @num_prod)",
               (integer(data, "num_prd", "Product"), integer(data, "num_cmd", "Order", required=False),
                integer(data, "qte", "Quantity produced", minimum=1), date_value(data, "date", "Date"),
                mat_json, emp_json), "@num_prod")
    return jsonify(num_prod=num), 201


# ---------------------------------------------------------------------------
# Bank operations (Accounting / Admin)
# ---------------------------------------------------------------------------
@bp.get("/api/bank/lookups")
@require("banque_edit")
def bank_lookups():
    return jsonify(
        branches=query("SELECT br.id_brh AS id, CONCAT(b.nom_bq, ' - ', br.nom_brh) AS nom "
                       "FROM branche br JOIN banque b ON b.id_bq = br.id_bq ORDER BY b.nom_bq, br.nom_brh"),
        caisse=query("SELECT * FROM v_caisse_non_deposee ORDER BY devise DESC"),
        fournisseurs=query("SELECT f.num_frs AS id, COALESCE(f.raison_sociale, fn_nom_complet(f.num_frs)) AS nom, "
                           "(SELECT GROUP_CONCAT(CONCAT(FORMAT(s.reste_du, 2), ' ', s.devise) SEPARATOR ' · ') "
                           " FROM v_solde_fournisseur s WHERE s.num_frs = f.num_frs AND s.reste_du > 0) AS reste_du "
                           "FROM fournisseur f ORDER BY nom"),
        payeurs=query("SELECT e.num_emp AS id, CONCAT(p.prenom_pers, ' ', p.nom_pers) AS nom, d.nom_dept "
                      "FROM employe e JOIN personne p ON p.num_pers = e.num_emp JOIN departement d ON d.id_dept = e.id_dept "
                      "WHERE e.actif AND d.nom_dept IN ('Accounting', 'Administration', 'Purchasing') ORDER BY p.nom_pers"),
        devises=query("SELECT code_arg AS code FROM argent ORDER BY id_arg"),
    )


@bp.post("/api/bank/deposit")
@require("banque_edit")
def bank_deposit():
    data = body()
    n = call("CALL sp_deposer_paiements(%s, %s, @nb)",
             (integer(data, "id_brh", "Branch"), date_value(data, "date", "Date")), "@nb")
    return jsonify(transactions=n)


def _month(data):
    value = text(data, "mois", "Month", max_len=7)
    try:
        year, month = (int(x) for x in value.split("-"))
        assert 2000 <= year <= 2100 and 1 <= month <= 12
    except (ValueError, AssertionError):
        raise InvalidInput("Month: format YYYY-MM expected.") from None
    return f"{year:04d}-{month:02d}-01"


@bp.get("/api/bank/salaries/preview")
@require("banque_edit")
def salaries_preview():
    mois = _month(request.args)
    return jsonify(mois=mois, employes=query(
        "SELECT e.num_emp, CONCAT(p.prenom_pers, ' ', p.nom_pers) AS nom, d.nom_dept, e.salaire_base, "
        "       a.code_arg AS devise, CONCAT(b.nom_bq, ' - ', br.nom_brh) AS banque, "
        "       CASE WHEN t.num_trans IS NOT NULL THEN 'DEJA_PAYE' "
        "            WHEN e.id_brh IS NULL THEN 'SANS_COMPTE' "
        "            WHEN e.date_embauche > LAST_DAY(%s) THEN 'PAS_ENCORE_EMBAUCHE' "
        "            ELSE 'A_PAYER' END AS etat "
        "FROM employe e JOIN personne p ON p.num_pers = e.num_emp JOIN departement d ON d.id_dept = e.id_dept "
        "JOIN argent a ON a.id_arg = e.id_arg_salaire LEFT JOIN branche br ON br.id_brh = e.id_brh "
        "LEFT JOIN banque b ON b.id_bq = br.id_bq "
        "LEFT JOIN transaction_bancaire t ON t.num_emp_benef = e.num_emp AND t.mois_salaire = %s "
        "WHERE e.actif ORDER BY etat, p.nom_pers", (mois, mois)))


@bp.post("/api/bank/salaries")
@require("banque_edit")
def pay_salaries():
    data = body()
    n = call("CALL sp_payer_salaires(%s, %s, @nb)", (_month(data), date_value(data, "date", "Transfer date")), "@nb")
    return jsonify(virements=n)


@bp.post("/api/bank/supplier-payment")
@require("banque_edit")
def pay_supplier():
    data = body()
    payer = integer(data, "num_emp", "Paid by", required=False) or g.user["num_emp"]
    if not payer:
        raise InvalidInput("Paid by: choose the employee making the payment.")
    mode = text(data, "mode", "Method", max_len=10)
    id_brh = integer(data, "id_brh", "Branch", required=False)
    if mode != "ESPECES" and not id_brh:
        raise InvalidInput("Branch: required for a transfer or cheque payment.")
    num = call("CALL sp_payer_fournisseur(%s, %s, %s, %s, %s, %s, %s, %s, @num_paie)",
               (integer(data, "num_frs", "Supplier"), decimal_value(data, "montant", "Amount", positive=True),
                text(data, "devise", "Currency", max_len=3).upper(), mode, payer,
                id_brh if mode != "ESPECES" else None, date_value(data, "date", "Date"),
                text(data, "description", "Description", required=False, max_len=100)), "@num_paie")
    return jsonify(num_paie=num), 201


# ---------------------------------------------------------------------------
# Reference lists
# ---------------------------------------------------------------------------
REFERENCE_LISTS = {
    # type: (label, SELECT for the list, extra field label, parent list)
    "categorie":      ("Categories", "SELECT num_catg AS id, nom_catg AS nom FROM categorie", None, None),
    "couleur":        ("Colours", "SELECT num_coul AS id, nom_coul AS nom FROM couleur", None, None),
    "groupe_age":     ("Age groups", "SELECT num_grp AS id, nom_grp AS nom FROM groupe_age", None, None),
    "marque":         ("Brands", "SELECT num_marq AS id, nom_marq AS nom FROM marque", None, None),
    "unite_mesure":   ("Units of measure", "SELECT num_unitm AS id, desc_unitm AS nom, symbole AS extra FROM unite_mesure",
                       "Symbol", None),
    "departement":    ("Departments", "SELECT id_dept AS id, nom_dept AS nom FROM departement", None, None),
    "specialisation": ("Specialties", "SELECT num_spec AS id, nom_spec AS nom FROM specialisation", None, None),
    "banque":         ("Banks", "SELECT id_bq AS id, nom_bq AS nom FROM banque", None, None),
    "branche":        ("Bank branches", "SELECT br.id_brh AS id, br.nom_brh AS nom, br.phone_brh AS extra, "
                       "br.id_bq AS parent, b.nom_bq AS parent_nom FROM branche br JOIN banque b ON b.id_bq = br.id_bq",
                       "Phone", "banque"),
    "pays":           ("Countries", "SELECT num_pays AS id, nom_pays AS nom FROM pays", None, None),
    "province":       ("Provinces", "SELECT pr.num_prov AS id, pr.nom_prov AS nom, pr.num_pays AS parent, "
                       "pa.nom_pays AS parent_nom FROM province pr JOIN pays pa ON pa.num_pays = pr.num_pays",
                       None, "pays"),
    "ville":          ("Cities", "SELECT v.num_vil AS id, v.nom_vil AS nom, v.num_prov AS parent, "
                       "pr.nom_prov AS parent_nom FROM ville v JOIN province pr ON pr.num_prov = v.num_prov",
                       None, "province"),
    "argent":         ("Currencies", "SELECT id_arg AS id, desc_arg AS nom, code_arg AS extra FROM argent",
                       "ISO code (3 letters)", None),
}
# Who may add values to a list (rename / delete: administrators only)
ADD_PERMISSION = {"marque": "achat_edit", "unite_mesure": "achat_edit"}


@bp.get("/api/admin/references")
@require("references")
def references():
    return jsonify([
        {"type": t, "label": label, "extra": extra, "parent": parent,
         "values": query(sql + " ORDER BY nom")}
        for t, (label, sql, extra, parent) in REFERENCE_LISTS.items()
    ])


def _ref_type(ref_type):
    if ref_type not in REFERENCE_LISTS:
        raise InvalidInput("Unknown list.")
    return ref_type


@bp.post("/api/references/<ref_type>")
@require(None)
def add_reference(ref_type):
    _ref_type(ref_type)
    if not (has("references") or (ref_type in ADD_PERMISSION and has(ADD_PERMISSION[ref_type]))):
        return jsonify(error="Access denied for your role"), 403
    data = body()
    num = call("CALL sp_reference_ajouter(%s, %s, %s, %s, @ref_id)",
               (ref_type, text(data, "nom", "Name", max_len=100), text(data, "extra", "Value", required=False, max_len=100),
                integer(data, "parent", "Parent", required=False)), "@ref_id")
    return jsonify(id=num), 201


@bp.patch("/api/references/<ref_type>/<int:ref_id>")
@require("references")
def rename_reference(ref_type, ref_id):
    data = body()
    call("CALL sp_reference_renommer(%s, %s, %s, %s)",
         (_ref_type(ref_type), ref_id, text(data, "nom", "Name", max_len=100),
          text(data, "extra", "Value", required=False, max_len=100)))
    return jsonify(ok=True)


@bp.delete("/api/references/<ref_type>/<int:ref_id>")
@require("references")
def delete_reference(ref_type, ref_id):
    call("CALL sp_reference_supprimer(%s, %s)", (_ref_type(ref_type), ref_id))
    return jsonify(ok=True)


# ---------------------------------------------------------------------------
# Invoice printing (2 copies; "Save as PDF" from the browser print dialog)
# ---------------------------------------------------------------------------
@bp.app_template_filter("money")
def money_filter(value, devise=""):
    if value is None:
        return "—"
    text_value = f"{float(value):,.2f}"
    symbol = {"USD": "$", "LBP": "LBP", "EUR": "€"}.get(devise, devise)
    return f"{text_value} {symbol}".strip()


@bp.get("/factures/<int:num>/imprimer")
def print_invoice(num):
    u = g.get("user")
    if not u or u["doit_changer_mdp"]:
        return redirect("/login")
    if u["role"] not in PERMISSIONS["factures"]:
        return "Access denied for your role", 403
    facture = one("SELECT * FROM v_facture_situation WHERE num_facture = %s", (num,))
    if not facture:
        return "Invoice not found", 404
    client = one(
        "SELECT CONCAT(p.prenom_pers, ' ', p.nom_pers) AS nom, p.phone_pers, p.email_pers, a.adresse_complete "
        "FROM personne p LEFT JOIN v_adresse a ON a.num_rue = p.num_rue WHERE p.num_pers = %s",
        (facture["num_client"],))
    entreprise = one(
        "SELECT e.nom_entreprise, e.phone_1, e.phone_2, e.email, a.adresse_complete "
        "FROM entreprise e LEFT JOIN v_adresse a ON a.num_rue = e.num_rue WHERE e.id_entreprise = 1") or {}
    lignes = query("SELECT nom_prd, nom_mod, nom_coul, qte, prix_unitaire, montant_ligne "
                   "FROM v_facture_imprimable WHERE num_facture = %s", (num,))
    paiements = query("SELECT date_paie, montant_paie, devise, mode_paie, montant_devise_facture "
                      "FROM v_paiement_detail WHERE num_facture = %s ORDER BY date_paie, num_paie", (num,))
    return render_template("facture.html", f=facture, client=client, entreprise=entreprise,
                           lignes=lignes, paiements=paiements,
                           copies=["Customer copy", "Company copy"])
