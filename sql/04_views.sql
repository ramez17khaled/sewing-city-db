-- =============================================================================
--  SEWING CITY - 04_views.sql
--  Read-only views for the application and for reporting.
-- =============================================================================

USE sewing_city;
SET NAMES utf8mb4 COLLATE utf8mb4_0900_ai_ci;

-- -----------------------------------------------------------------------------
-- People
-- -----------------------------------------------------------------------------
CREATE OR REPLACE DEFINER = 'sc_owner'@'localhost' SQL SECURITY DEFINER VIEW v_adresse AS
SELECT r.num_rue, r.nom_rue, v.num_vil, v.nom_vil, pr.num_prov, pr.nom_prov,
       pa.num_pays, pa.nom_pays,
       CONCAT_WS(', ', r.nom_rue, v.nom_vil, pr.nom_prov, pa.nom_pays) AS adresse_complete
FROM rue r
JOIN ville v     ON v.num_vil   = r.num_vil
JOIN province pr ON pr.num_prov = v.num_prov
JOIN pays pa     ON pa.num_pays = pr.num_pays;

CREATE OR REPLACE DEFINER = 'sc_owner'@'localhost' SQL SECURITY DEFINER VIEW v_personne AS
SELECT p.num_pers, p.type_pers, p.prenom_pers, p.nom_pers,
       CONCAT(p.prenom_pers, ' ', p.nom_pers) AS nom_complet,
       p.phone_pers, p.email_pers, a.nom_vil, a.adresse_complete
FROM personne p
LEFT JOIN v_adresse a ON a.num_rue = p.num_rue;

CREATE OR REPLACE DEFINER = 'sc_owner'@'localhost' SQL SECURITY DEFINER VIEW v_client AS
SELECT c.num_client, vp.nom_complet, vp.phone_pers, vp.email_pers, vp.nom_vil, vp.adresse_complete
FROM client c
JOIN v_personne vp ON vp.num_pers = c.num_client;

CREATE OR REPLACE DEFINER = 'sc_owner'@'localhost' SQL SECURITY DEFINER VIEW v_fournisseur AS
SELECT f.num_frs, f.raison_sociale, vp.nom_complet AS contact, vp.phone_pers, vp.email_pers,
       vp.nom_vil, vp.adresse_complete
FROM fournisseur f
JOIN v_personne vp ON vp.num_pers = f.num_frs;

CREATE OR REPLACE DEFINER = 'sc_owner'@'localhost' SQL SECURITY DEFINER VIEW v_employe AS
SELECT e.num_emp, vp.nom_complet, e.prenom_pere_emp, e.datenais_emp,
       fn_age(e.datenais_emp, NULL) AS age, e.date_embauche,
       d.nom_dept, s.nom_spec, e.salaire_base, a.code_arg AS devise_salaire,
       b.nom_bq, br.nom_brh, e.num_compte, e.actif,
       vp.phone_pers, vp.email_pers, vp.adresse_complete
FROM employe e
JOIN v_personne vp      ON vp.num_pers = e.num_emp
JOIN departement d      ON d.id_dept   = e.id_dept
JOIN specialisation s   ON s.num_spec  = e.num_spec
JOIN argent a           ON a.id_arg    = e.id_arg_salaire
LEFT JOIN branche br    ON br.id_brh   = e.id_brh
LEFT JOIN banque b      ON b.id_bq     = br.id_bq;

-- Persons that do not have their sub-type row yet (XT partition "totality" check)
CREATE OR REPLACE DEFINER = 'sc_owner'@'localhost' SQL SECURITY DEFINER VIEW v_controle_personne_sans_role AS
SELECT p.num_pers, p.type_pers, CONCAT(p.prenom_pers, ' ', p.nom_pers) AS nom_complet
FROM personne p
LEFT JOIN client c      ON c.num_client = p.num_pers
LEFT JOIN fournisseur f ON f.num_frs    = p.num_pers
LEFT JOIN employe e     ON e.num_emp    = p.num_pers
WHERE c.num_client IS NULL AND f.num_frs IS NULL AND e.num_emp IS NULL;

-- -----------------------------------------------------------------------------
-- Catalogue
-- -----------------------------------------------------------------------------
CREATE OR REPLACE DEFINER = 'sc_owner'@'localhost' SQL SECURITY DEFINER VIEW v_produit AS
SELECT p.num_prd, p.nom_prd, m.nom_mod, m.remq_mod, c.nom_catg, g.nom_grp, co.nom_coul,
       p.prix_unitaire AS prix_usd, p.actif
FROM produit p
JOIN modele m      ON m.num_mod   = p.num_mod
JOIN categorie c   ON c.num_catg  = p.num_catg
JOIN groupe_age g  ON g.num_grp   = p.num_grp
JOIN couleur co    ON co.num_coul = p.num_coul;

-- -----------------------------------------------------------------------------
-- Orders
-- -----------------------------------------------------------------------------
CREATE OR REPLACE DEFINER = 'sc_owner'@'localhost' SQL SECURITY DEFINER VIEW v_commande_detail AS
SELECT cmd.num_cmd, cmd.date_cmd, cmd.statut,
       cmd.num_client, fn_nom_complet(cmd.num_client) AS client,
       cmd.num_frs, f.raison_sociale AS fournisseur,
       cp.num_prd, vp.nom_prd, vp.nom_mod, vp.nom_coul, cp.qte, cp.caracteristiques,
       vp.prix_usd, cp.qte * vp.prix_usd AS montant_usd
FROM commande cmd
JOIN commande_produit cp ON cp.num_cmd = cmd.num_cmd
JOIN v_produit vp        ON vp.num_prd = cp.num_prd
LEFT JOIN fournisseur f  ON f.num_frs  = cmd.num_frs;

CREATE OR REPLACE DEFINER = 'sc_owner'@'localhost' SQL SECURITY DEFINER VIEW v_commande_resume AS
SELECT cmd.num_cmd, cmd.date_cmd, cmd.statut, fn_nom_complet(cmd.num_client) AS client,
       COUNT(cp.num_prd) AS nb_produits, COALESCE(SUM(cp.qte), 0) AS qte_totale,
       COALESCE(SUM(cp.qte * p.prix_unitaire), 0) AS montant_catalogue_usd
FROM commande cmd
LEFT JOIN commande_produit cp ON cp.num_cmd = cmd.num_cmd
LEFT JOIN produit p           ON p.num_prd  = cp.num_prd
GROUP BY cmd.num_cmd, cmd.date_cmd, cmd.statut, cmd.num_client;

-- -----------------------------------------------------------------------------
-- Invoices & payments
-- -----------------------------------------------------------------------------
CREATE OR REPLACE DEFINER = 'sc_owner'@'localhost' SQL SECURITY DEFINER VIEW v_facture_situation AS
SELECT f.num_facture, f.date_facture, f.num_cmd,
       cmd.num_client, fn_nom_complet(cmd.num_client) AS client,
       a.code_arg AS devise,
       fn_total_facture(f.num_facture)  AS total,
       fn_montant_paye(f.num_facture)   AS paye,
       fn_reste_a_payer(f.num_facture)  AS reste,
       CASE
           WHEN fn_montant_paye(f.num_facture) = 0                                THEN 'IMPAYEE'
           WHEN fn_reste_a_payer(f.num_facture) = 0                               THEN 'PAYEE'
           ELSE 'PARTIELLE'
       END AS statut_paiement,
       (SELECT COUNT(*) FROM paiement p WHERE p.num_facture = f.num_facture) AS nb_paiements,
       fn_nom_complet(f.num_emp_vendeur) AS vendeur
FROM facture f
JOIN commande cmd ON cmd.num_cmd = f.num_cmd
JOIN argent a     ON a.id_arg    = f.id_arg;

CREATE OR REPLACE DEFINER = 'sc_owner'@'localhost' SQL SECURITY DEFINER VIEW v_facture_imprimable AS
SELECT f.num_facture, f.date_facture, f.nb_copies,
       vc.nom_complet AS client, vc.phone_pers AS phone_client, vc.adresse_complete AS adresse_client,
       vp.nom_prd, vp.nom_mod, vp.nom_coul, fl.qte, fl.prix_unitaire,
       fl.qte * fl.prix_unitaire AS montant_ligne, a.code_arg AS devise,
       en.nom_entreprise, en.phone_1 AS phone_entreprise_1, en.phone_2 AS phone_entreprise_2
FROM facture f
LEFT JOIN entreprise en ON en.id_entreprise = 1
JOIN commande cmd      ON cmd.num_cmd     = f.num_cmd
JOIN v_client vc       ON vc.num_client   = cmd.num_client
JOIN facture_ligne fl  ON fl.num_facture  = f.num_facture
JOIN v_produit vp      ON vp.num_prd      = fl.num_prd
JOIN argent a          ON a.id_arg        = f.id_arg;

CREATE OR REPLACE DEFINER = 'sc_owner'@'localhost' SQL SECURITY DEFINER VIEW v_paiement_detail AS
SELECT p.num_paie, p.date_paie,
       CASE WHEN p.num_facture IS NOT NULL THEN 'CLIENT' ELSE 'FOURNISSEUR' END AS type_paiement,
       p.num_facture,
       COALESCE(fn_nom_complet(cmd.num_client), f.raison_sociale) AS tiers,
       p.montant_paie, a.code_arg AS devise, p.taux_change,
       ROUND(p.montant_paie * p.taux_change, 2) AS montant_devise_facture,
       p.mode_paie, p.desc_paie,
       fn_nom_complet(p.num_emp) AS employe,
       p.num_trans,
       CASE WHEN p.num_trans IS NULL THEN 'NON' ELSE 'OUI' END AS depose_banque
FROM paiement p
JOIN argent a            ON a.id_arg      = p.id_arg
LEFT JOIN facture fa     ON fa.num_facture = p.num_facture
LEFT JOIN commande cmd   ON cmd.num_cmd    = fa.num_cmd
LEFT JOIN fournisseur f  ON f.num_frs      = p.num_frs;

-- Client payments not yet deposited at the bank, per currency
CREATE OR REPLACE DEFINER = 'sc_owner'@'localhost' SQL SECURITY DEFINER VIEW v_caisse_non_deposee AS
SELECT a.code_arg AS devise, COUNT(*) AS nb_paiements, SUM(p.montant_paie) AS montant
FROM paiement p
JOIN argent a ON a.id_arg = p.id_arg
WHERE p.num_facture IS NOT NULL AND p.num_trans IS NULL
GROUP BY a.code_arg;

-- Client balance (unpaid amount per client and currency)
CREATE OR REPLACE DEFINER = 'sc_owner'@'localhost' SQL SECURITY DEFINER VIEW v_solde_client AS
SELECT vfs.num_client, vfs.client, vfs.devise,
       COUNT(*) AS nb_factures, SUM(vfs.total) AS total_facture,
       SUM(vfs.paye) AS total_paye, SUM(vfs.reste) AS reste_a_payer
FROM v_facture_situation vfs
GROUP BY vfs.num_client, vfs.client, vfs.devise;

-- Monthly turnover (invoiced) per currency - never mix USD and LBP
CREATE OR REPLACE DEFINER = 'sc_owner'@'localhost' SQL SECURITY DEFINER VIEW v_chiffre_affaires_mensuel AS
SELECT DATE_FORMAT(f.date_facture, '%Y-%m') AS mois, a.code_arg AS devise,
       COUNT(DISTINCT f.num_facture) AS nb_factures,
       SUM(fl.qte * fl.prix_unitaire) AS chiffre_affaires
FROM facture f
JOIN facture_ligne fl ON fl.num_facture = f.num_facture
JOIN argent a         ON a.id_arg       = f.id_arg
GROUP BY DATE_FORMAT(f.date_facture, '%Y-%m'), a.code_arg;

-- Best-selling products
CREATE OR REPLACE DEFINER = 'sc_owner'@'localhost' SQL SECURITY DEFINER VIEW v_ventes_par_produit AS
SELECT vp.num_prd, vp.nom_prd, vp.nom_mod, vp.nom_catg, a.code_arg AS devise,
       SUM(fl.qte) AS qte_vendue, SUM(fl.qte * fl.prix_unitaire) AS montant
FROM facture_ligne fl
JOIN facture f   ON f.num_facture = fl.num_facture
JOIN argent a    ON a.id_arg      = f.id_arg
JOIN v_produit vp ON vp.num_prd   = fl.num_prd
GROUP BY vp.num_prd, vp.nom_prd, vp.nom_mod, vp.nom_catg, a.code_arg;

-- -----------------------------------------------------------------------------
-- Bank
-- -----------------------------------------------------------------------------
CREATE OR REPLACE DEFINER = 'sc_owner'@'localhost' SQL SECURITY DEFINER VIEW v_transaction_detail AS
SELECT t.num_trans, t.date_trans, tt.code_type, tt.desc_type, tt.sens,
       t.valeur_trans, a.code_arg AS devise,
       b.nom_bq, br.nom_brh,
       fn_nom_complet(t.num_emp_benef) AS beneficiaire, t.mois_salaire, t.reference,
       (SELECT COUNT(*) FROM paiement p WHERE p.num_trans = t.num_trans) AS nb_paiements_lies
FROM transaction_bancaire t
JOIN type_transaction tt ON tt.id_type = t.id_type
JOIN argent a            ON a.id_arg   = t.id_arg
JOIN branche br          ON br.id_brh  = t.id_brh
JOIN banque b            ON b.id_bq    = br.id_bq;

-- Net movement per bank and currency (ENTREE - SORTIE)
CREATE OR REPLACE DEFINER = 'sc_owner'@'localhost' SQL SECURITY DEFINER VIEW v_solde_banque AS
SELECT b.nom_bq, a.code_arg AS devise,
       SUM(CASE WHEN tt.sens = 'ENTREE' THEN t.valeur_trans ELSE 0 END) AS total_entrees,
       SUM(CASE WHEN tt.sens = 'SORTIE' THEN t.valeur_trans ELSE 0 END) AS total_sorties,
       SUM(CASE WHEN tt.sens = 'ENTREE' THEN t.valeur_trans ELSE -t.valeur_trans END) AS solde_mouvements
FROM transaction_bancaire t
JOIN type_transaction tt ON tt.id_type = t.id_type
JOIN argent a            ON a.id_arg   = t.id_arg
JOIN branche br          ON br.id_brh  = t.id_brh
JOIN banque b            ON b.id_bq    = br.id_bq
GROUP BY b.nom_bq, a.code_arg;

CREATE OR REPLACE DEFINER = 'sc_owner'@'localhost' SQL SECURITY DEFINER VIEW v_salaires_payes AS
SELECT DATE_FORMAT(t.mois_salaire, '%Y-%m') AS mois, t.num_emp_benef AS num_emp,
       fn_nom_complet(t.num_emp_benef) AS employe, t.valeur_trans AS montant,
       a.code_arg AS devise, t.date_trans, b.nom_bq, br.nom_brh
FROM transaction_bancaire t
JOIN argent a   ON a.id_arg  = t.id_arg
JOIN branche br ON br.id_brh = t.id_brh
JOIN banque b   ON b.id_bq   = br.id_bq
WHERE t.num_emp_benef IS NOT NULL;

-- -----------------------------------------------------------------------------
-- Raw materials & production
-- -----------------------------------------------------------------------------
CREATE OR REPLACE DEFINER = 'sc_owner'@'localhost' SQL SECURITY DEFINER VIEW v_stock_matiere AS
SELECT m.num_mat, m.nom_mat, mq.nom_marq, u.symbole AS unite,
       COALESCE(e.qte_entree, 0) AS qte_entree,
       COALESCE(s.qte_sortie, 0) AS qte_sortie,
       COALESCE(e.qte_entree, 0) - COALESCE(s.qte_sortie, 0) AS stock,
       m.seuil_alerte,
       (COALESCE(e.qte_entree, 0) - COALESCE(s.qte_sortie, 0)) <= m.seuil_alerte AS a_commander
FROM matiere_premiere m
JOIN marque mq       ON mq.num_marq = m.num_marq
JOIN unite_mesure u  ON u.num_unitm = m.num_unitm
LEFT JOIN (SELECT num_mat, SUM(qte) AS qte_entree FROM bon_livraison_ligne GROUP BY num_mat) e
       ON e.num_mat = m.num_mat
LEFT JOIN (SELECT num_mat, SUM(qte) AS qte_sortie FROM production_matiere GROUP BY num_mat) s
       ON s.num_mat = m.num_mat;

CREATE OR REPLACE DEFINER = 'sc_owner'@'localhost' SQL SECURITY DEFINER VIEW v_achats_fournisseur AS
SELECT bl.num_bl, bl.date_bl, f.num_frs, f.raison_sociale, a.code_arg AS devise,
       COUNT(*) AS nb_lignes, CAST(SUM(bll.qte * bll.prix_unitaire) AS DECIMAL(15,2)) AS montant
FROM bon_livraison bl
JOIN fournisseur f          ON f.num_frs = bl.num_frs
JOIN argent a               ON a.id_arg  = bl.id_arg
JOIN bon_livraison_ligne bll ON bll.num_bl = bl.num_bl
GROUP BY bl.num_bl, bl.date_bl, f.num_frs, f.raison_sociale, a.code_arg;

-- What we owe each supplier = deliveries - payments (per currency)
CREATE OR REPLACE DEFINER = 'sc_owner'@'localhost' SQL SECURITY DEFINER VIEW v_solde_fournisseur AS
SELECT f.num_frs, f.raison_sociale, a.code_arg AS devise,
       CAST(COALESCE(ach.montant, 0) AS DECIMAL(15,2)) AS total_achats,
       CAST(COALESCE(pai.montant, 0) AS DECIMAL(15,2)) AS total_paye,
       CAST(COALESCE(ach.montant, 0) - COALESCE(pai.montant, 0) AS DECIMAL(15,2)) AS reste_du
FROM fournisseur f
CROSS JOIN argent a
LEFT JOIN (SELECT bl.num_frs, bl.id_arg, SUM(bll.qte * bll.prix_unitaire) AS montant
           FROM bon_livraison bl JOIN bon_livraison_ligne bll ON bll.num_bl = bl.num_bl
           GROUP BY bl.num_frs, bl.id_arg) ach
       ON ach.num_frs = f.num_frs AND ach.id_arg = a.id_arg
LEFT JOIN (SELECT num_frs, id_arg, SUM(montant_paie) AS montant
           FROM paiement WHERE num_frs IS NOT NULL GROUP BY num_frs, id_arg) pai
       ON pai.num_frs = f.num_frs AND pai.id_arg = a.id_arg
WHERE ach.montant IS NOT NULL OR pai.montant IS NOT NULL;

CREATE OR REPLACE DEFINER = 'sc_owner'@'localhost' SQL SECURITY DEFINER VIEW v_production_detail AS
SELECT pr.num_prod, pr.date_prod, pr.num_cmd, vp.nom_prd, vp.nom_mod, vp.nom_coul,
       pr.qte_produite,
       (SELECT COUNT(*) FROM employe_production ep WHERE ep.num_prod = pr.num_prod) AS nb_employes,
       (SELECT GROUP_CONCAT(CONCAT(m.nom_mat, ' ', pm.qte, ' ', u.symbole) SEPARATOR ', ')
          FROM production_matiere pm
          JOIN matiere_premiere m ON m.num_mat   = pm.num_mat
          JOIN unite_mesure u     ON u.num_unitm = m.num_unitm
         WHERE pm.num_prod = pr.num_prod) AS matieres_utilisees
FROM production pr
JOIN v_produit vp ON vp.num_prd = pr.num_prd;

CREATE OR REPLACE DEFINER = 'sc_owner'@'localhost' SQL SECURITY DEFINER VIEW v_productivite_employe AS
SELECT e.num_emp, fn_nom_complet(e.num_emp) AS employe, s.nom_spec,
       COUNT(ep.num_prod) AS nb_productions, COALESCE(SUM(ep.qte), 0) AS pieces_produites
FROM employe e
JOIN specialisation s           ON s.num_spec = e.num_spec
LEFT JOIN employe_production ep ON ep.num_emp = e.num_emp
GROUP BY e.num_emp, s.nom_spec;
