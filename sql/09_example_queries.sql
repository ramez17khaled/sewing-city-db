-- =============================================================================
--  SEWING CITY - 09_example_queries.sql
--  Example business queries (read-only). NOT part of the install.
--  Run after installing the sample data:  mysql -u root -p < sql/09_example_queries.sql
-- =============================================================================

USE sewing_city;
SET NAMES utf8mb4 COLLATE utf8mb4_0900_ai_ci;

-- 1. Client directory with full address
SELECT num_client, nom_complet, phone_pers, adresse_complete
FROM v_client
ORDER BY nom_complet;

-- 2. Catalogue: active products with model, category, colour and price
SELECT num_prd, nom_prd, nom_mod, nom_catg, nom_grp, nom_coul, prix_usd
FROM v_produit
WHERE actif
ORDER BY nom_catg, prix_usd DESC;

-- 3. Orders in progress (not delivered, not cancelled) and what they contain
SELECT num_cmd, date_cmd, statut, client, nom_prd, qte, caracteristiques
FROM v_commande_detail
WHERE statut IN ('EN_ATTENTE', 'EN_PRODUCTION', 'PRETE')
ORDER BY date_cmd;

-- 4. Situation of every invoice (total / paid / remaining)
SELECT num_facture, date_facture, client, devise, total, paye, reste, statut_paiement
FROM v_facture_situation
ORDER BY date_facture;

-- 5. Clients who still owe money, per currency
SELECT client, devise, reste_a_payer
FROM v_solde_client
WHERE reste_a_payer > 0
ORDER BY reste_a_payer DESC;

-- 6. Payment history of one invoice (instalments, currencies, exchange rate)
SELECT num_paie, date_paie, montant_paie, devise, taux_change, montant_devise_facture,
       mode_paie, desc_paie, depose_banque
FROM v_paiement_detail
WHERE num_facture = 3
ORDER BY date_paie;

-- 7. Payments by method and currency
SELECT mode_paie, devise, COUNT(*) AS nb, SUM(montant_paie) AS total
FROM v_paiement_detail
WHERE type_paiement = 'CLIENT'
GROUP BY mode_paie, devise
ORDER BY devise, total DESC;

-- 8. Monthly turnover per currency (USD and LBP are never added together)
SELECT * FROM v_chiffre_affaires_mensuel ORDER BY mois, devise;

-- 9. Top 5 best-selling products (quantity)
SELECT nom_prd, nom_catg, SUM(qte_vendue) AS qte_vendue
FROM v_ventes_par_produit
GROUP BY num_prd, nom_prd, nom_catg
ORDER BY qte_vendue DESC
LIMIT 5;

-- 10. Best clients (USD invoices)
SELECT client, COUNT(*) AS nb_factures, SUM(total) AS total_usd
FROM v_facture_situation
WHERE devise = 'USD'
GROUP BY num_client, client
ORDER BY total_usd DESC;

-- 11. Raw-material stock and items to re-order
SELECT nom_mat, nom_marq, stock, unite, seuil_alerte, IF(a_commander, 'OUI', 'non') AS a_commander
FROM v_stock_matiere
ORDER BY a_commander DESC, nom_mat;

-- 12. What we owe to each supplier
SELECT raison_sociale, devise, total_achats, total_paye, reste_du
FROM v_solde_fournisseur
ORDER BY reste_du DESC;

-- 13. Raw materials consumed per product (cost of production in USD,
--     average purchase price from USD delivery notes)
SELECT p.nom_prd, m.nom_mat, SUM(pm.qte) AS qte_utilisee, u.symbole,
       ROUND(SUM(pm.qte) * prix.prix_moyen, 2) AS cout_estime_usd
FROM production pr
JOIN production_matiere pm ON pm.num_prod = pr.num_prod
JOIN matiere_premiere m    ON m.num_mat   = pm.num_mat
JOIN unite_mesure u        ON u.num_unitm = m.num_unitm
JOIN produit p             ON p.num_prd   = pr.num_prd
LEFT JOIN (SELECT bll.num_mat, SUM(bll.qte * bll.prix_unitaire) / SUM(bll.qte) AS prix_moyen
           FROM bon_livraison_ligne bll
           JOIN bon_livraison bl ON bl.num_bl = bll.num_bl
           WHERE bl.id_arg = fn_id_argent('USD')
           GROUP BY bll.num_mat) prix ON prix.num_mat = m.num_mat
GROUP BY p.nom_prd, m.nom_mat, u.symbole, prix.prix_moyen
ORDER BY p.nom_prd, m.nom_mat;

-- 14. Workshop productivity
SELECT employe, nom_spec, nb_productions, pieces_produites
FROM v_productivite_employe
WHERE pieces_produites > 0
ORDER BY pieces_produites DESC;

-- 15. Employees by department with salary
SELECT nom_dept, nom_complet, nom_spec, salaire_base, devise_salaire, age,
       TIMESTAMPDIFF(YEAR, date_embauche, CURDATE()) AS anciennete
FROM v_employe
WHERE actif
ORDER BY nom_dept, nom_complet;

-- 16. Payroll per month and currency
SELECT mois, devise, COUNT(*) AS nb_virements, SUM(montant) AS total
FROM v_salaires_payes
GROUP BY mois, devise
ORDER BY mois, devise;

-- 17. Bank movements per bank and currency
SELECT * FROM v_solde_banque ORDER BY nom_bq, devise;

-- 18. Cash register: client payments not yet deposited at the bank
SELECT * FROM v_caisse_non_deposee;

-- 19. Printable invoice (2 copies: client + company)
SELECT * FROM v_facture_imprimable WHERE num_facture = 2;

-- 20. Clients per city (where do our clients come from?)
SELECT a.nom_vil, a.nom_prov, COUNT(*) AS nb_clients
FROM client c
JOIN personne p  ON p.num_pers = c.num_client
JOIN v_adresse a ON a.num_rue  = p.num_rue
GROUP BY a.nom_vil, a.nom_prov
ORDER BY nb_clients DESC;

-- 21. Audit trail of the last money operations
SELECT date_action, nom_table, operation, cle, utilisateur, nouvelles
FROM journal_audit
ORDER BY id_audit DESC
LIMIT 10;
