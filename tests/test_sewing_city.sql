-- =============================================================================
--  SEWING CITY - tests/test_sewing_city.sql
--  Automated tests. Run AFTER a full install WITH the sample data (00 -> 08).
--    * positive tests : expected values computed from the sample data
--    * negative tests : every integrity rule must reject invalid data
--  The script ends with an error (non-zero exit code) if any test fails.
--  Helpers live in a separate schema `sewing_city_tests` (dropped at the end).
-- =============================================================================

SET NAMES utf8mb4 COLLATE utf8mb4_0900_ai_ci;

DROP DATABASE IF EXISTS sewing_city_tests;
CREATE DATABASE sewing_city_tests;
USE sewing_city_tests;

CREATE TABLE resultat (
    id       INT AUTO_INCREMENT PRIMARY KEY,
    test     VARCHAR(120) NOT NULL,
    ok       BOOLEAN      NOT NULL,
    detail   VARCHAR(500) NULL
);

DELIMITER $$

-- Positive assertion: p_condition must be TRUE
CREATE PROCEDURE t_assert(IN p_test VARCHAR(120), IN p_condition BOOLEAN, IN p_detail VARCHAR(500))
BEGIN
    INSERT INTO resultat (test, ok, detail) VALUES (p_test, COALESCE(p_condition, FALSE), p_detail);
END$$

-- Negative assertion: p_sql must FAIL with an error message containing p_attendu.
-- Qualify names with `sewing_city.`: prepared statements run in this helper's schema.
CREATE PROCEDURE t_expect_error(IN p_test VARCHAR(120), IN p_sql TEXT, IN p_attendu VARCHAR(200))
BEGIN
    DECLARE v_erreur BOOLEAN DEFAULT FALSE;
    DECLARE v_message VARCHAR(500) DEFAULT '';
    BEGIN
        DECLARE CONTINUE HANDLER FOR SQLEXCEPTION, SQLWARNING  -- invalid ENUM = SQLSTATE 01000
        BEGIN
            IF NOT v_erreur THEN   -- keep the first error only
                GET STACKED DIAGNOSTICS CONDITION 1 v_message = MESSAGE_TEXT;
                SET v_erreur = TRUE;
            END IF;
        END;
        SET @t_sql = p_sql;
        PREPARE stmt FROM @t_sql;   -- re-preparing `stmt` frees the previous one
        EXECUTE stmt;
    END;
    INSERT INTO resultat (test, ok, detail)
    VALUES (p_test,
            v_erreur AND (p_attendu IS NULL OR v_message LIKE CONCAT('%', p_attendu, '%')),
            IF(v_erreur, v_message, 'NO ERROR RAISED'));
END$$

-- Raises an error (non-zero exit code of the mysql client) when a test failed
CREATE PROCEDURE t_finish()
BEGIN
    IF EXISTS (SELECT 1 FROM resultat WHERE NOT ok) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'SOME TESTS FAILED (details kept in schema sewing_city_tests)';
    END IF;
END$$

DELIMITER ;

USE sewing_city;

-- -----------------------------------------------------------------------------
-- 1. STRUCTURE
-- -----------------------------------------------------------------------------
CALL sewing_city_tests.t_assert('structure: 39 tables',
    (SELECT COUNT(*) FROM information_schema.tables
      WHERE table_schema = 'sewing_city' AND table_type = 'BASE TABLE') = 39, NULL);
CALL sewing_city_tests.t_assert('structure: 24 views',
    (SELECT COUNT(*) FROM information_schema.views WHERE table_schema = 'sewing_city') = 24, NULL);
CALL sewing_city_tests.t_assert('structure: 29 procedures + 8 functions',
    (SELECT COUNT(*) FROM information_schema.routines WHERE routine_schema = 'sewing_city') = 37, NULL);
CALL sewing_city_tests.t_assert('structure: 25 triggers',
    (SELECT COUNT(*) FROM information_schema.triggers WHERE trigger_schema = 'sewing_city') = 25, NULL);

-- -----------------------------------------------------------------------------
-- 2. SAMPLE DATA / BUSINESS RESULTS
-- -----------------------------------------------------------------------------
CALL sewing_city_tests.t_assert('personnes: 12 employes, 4 fournisseurs, 10 clients',
    (SELECT COUNT(*) FROM employe) = 12 AND (SELECT COUNT(*) FROM fournisseur) = 4
    AND (SELECT COUNT(*) FROM client) = 10, NULL);
CALL sewing_city_tests.t_assert('XT partition: every person has its role row',
    (SELECT COUNT(*) FROM v_controle_personne_sans_role) = 0, NULL);
CALL sewing_city_tests.t_assert('facture 1: 245 USD paid',
    fn_total_facture(1) = 245 AND fn_reste_a_payer(1) = 0, NULL);
CALL sewing_city_tests.t_assert('facture 2: 3 instalments = 2760 USD',
    (SELECT total FROM v_facture_situation WHERE num_facture = 2) = 2760
    AND (SELECT nb_paiements FROM v_facture_situation WHERE num_facture = 2) = 3
    AND (SELECT statut_paiement FROM v_facture_situation WHERE num_facture = 2) = 'PAYEE', NULL);
CALL sewing_city_tests.t_assert('facture 3: USD + LBP payment, 350 USD left',
    fn_montant_paye(3) = 600 AND fn_reste_a_payer(3) = 350, NULL);
CALL sewing_city_tests.t_assert('facture 4: LBP invoice = 171 840 000 LBP',
    fn_total_facture(4) = 171840000 AND fn_reste_a_payer(4) = 0, NULL);
CALL sewing_city_tests.t_assert('facture 5: unpaid',
    (SELECT statut_paiement FROM v_facture_situation WHERE num_facture = 5) = 'IMPAYEE', NULL);
CALL sewing_city_tests.t_assert('turnover never mixes currencies',
    (SELECT COUNT(DISTINCT devise) FROM v_chiffre_affaires_mensuel) = 2, NULL);
CALL sewing_city_tests.t_assert('cash not deposited: 985 USD and 71 840 000 LBP',
    (SELECT montant FROM v_caisse_non_deposee WHERE devise = 'USD') = 985
    AND (SELECT montant FROM v_caisse_non_deposee WHERE devise = 'LBP') = 71840000, NULL);
CALL sewing_city_tests.t_assert('deposits: Feb LBP deposit = 108 950 000',
    (SELECT valeur_trans FROM v_transaction_detail
      WHERE code_type = 'DEPOT_CLIENT' AND devise = 'LBP') = 108950000, NULL);
CALL sewing_city_tests.t_assert('stock: coton 212.5 m',
    fn_stock_matiere(1) = 212.5, NULL);
CALL sewing_city_tests.t_assert('supplier balance: Akkar Fabrics owes 1570 USD',
    (SELECT reste_du FROM v_solde_fournisseur WHERE num_frs = 13 AND devise = 'USD') = 1570, NULL);
CALL sewing_city_tests.t_assert('salaries: 11 transfers x 3 months',
    (SELECT COUNT(*) FROM v_salaires_payes) = 33, NULL);
CALL sewing_city_tests.t_assert('order statuses',
    (SELECT statut FROM commande WHERE num_cmd = 7) = 'EN_PRODUCTION'
    AND (SELECT statut FROM commande WHERE num_cmd = 8) = 'EN_ATTENTE'
    AND (SELECT statut FROM commande WHERE num_cmd = 9) = 'ANNULEE', NULL);
CALL sewing_city_tests.t_assert('audit log filled',
    (SELECT COUNT(*) FROM journal_audit WHERE nom_table = 'paiement') >= 14, NULL);

-- Running the salary procedure twice must not pay anyone twice
CALL sp_payer_salaires('2026-03-15', '2026-03-31', @nb);
CALL sewing_city_tests.t_assert('salaries: idempotent', @nb = 0, CONCAT('new transfers: ', @nb));

-- -----------------------------------------------------------------------------
-- 3. INTEGRITY RULES (must be rejected)
-- -----------------------------------------------------------------------------
CALL sewing_city_tests.t_expect_error('paiement: cannot exceed the invoice balance',
    'CALL sewing_city.sp_enregistrer_paiement(3, 350.01, ''USD'', NULL, ''ESPECES'', 3, ''2026-03-01'', NULL, @x)',
    'exceeds the remaining balance');
CALL sewing_city_tests.t_expect_error('paiement: LBP payment converted cannot exceed the balance',
    'CALL sewing_city.sp_enregistrer_paiement(3, 40000000, ''LBP'', 1/89500, ''ESPECES'', 3, ''2026-03-01'', NULL, @x)',
    'exceeds the remaining balance');
CALL sewing_city_tests.t_expect_error('paiement: rate must be 1 in invoice currency',
    'CALL sewing_city.sp_enregistrer_paiement(3, 10, ''USD'', 2, ''ESPECES'', 3, ''2026-03-01'', NULL, @x)',
    'exchange rate must be 1');
CALL sewing_city_tests.t_expect_error('paiement: not before the invoice date',
    'CALL sewing_city.sp_enregistrer_paiement(3, 10, ''USD'', NULL, ''ESPECES'', 3, ''2026-01-01'', NULL, @x)',
    'before the invoice date');
CALL sewing_city_tests.t_expect_error('paiement: amount must be positive',
    'CALL sewing_city.sp_enregistrer_paiement(3, -5, ''USD'', NULL, ''ESPECES'', 3, ''2026-03-01'', NULL, @x)',
    'ck_paiement_montant');
CALL sewing_city_tests.t_expect_error('paiement: either an invoice or a supplier',
    'INSERT INTO sewing_city.paiement (montant_paie, id_arg, num_emp) VALUES (10, 1, 3)',
    'ck_paiement_cible');
CALL sewing_city_tests.t_expect_error('paiement: unknown currency',
    'CALL sewing_city.sp_enregistrer_paiement(3, 10, ''XXX'', NULL, ''ESPECES'', 3, ''2026-03-01'', NULL, @x)',
    'Unknown currency');
CALL sewing_city_tests.t_expect_error('paiement: deposited payment cannot be deleted',
    'DELETE FROM sewing_city.paiement WHERE num_paie = 1', 'cannot be deleted');
CALL sewing_city_tests.t_expect_error('paiement: deposited payment cannot be modified',
    'UPDATE sewing_city.paiement SET montant_paie = 1 WHERE num_paie = 1', 'cannot be modified');
CALL sewing_city_tests.t_expect_error('transaction: cannot be deleted',
    'DELETE FROM sewing_city.transaction_bancaire WHERE num_trans = 1', 'cannot be deleted');
CALL sewing_city_tests.t_expect_error('transaction: value must be positive',
    'INSERT INTO sewing_city.transaction_bancaire (date_trans, valeur_trans, id_type, id_arg, id_brh) VALUES (''2026-03-01'', 0, 1, 1, 1)',
    'ck_transaction_valeur');
CALL sewing_city_tests.t_expect_error('transaction: one salary per employee per month',
    'INSERT INTO sewing_city.transaction_bancaire (date_trans, valeur_trans, id_type, id_arg, id_brh, num_emp_benef, mois_salaire) VALUES (''2026-03-31'', 10, 2, 1, 1, 1, ''2026-03-01'')',
    'uq_transaction_salaire');
CALL sewing_city_tests.t_expect_error('transaction: salary goes to the employee branch',
    'INSERT INTO sewing_city.transaction_bancaire (date_trans, valeur_trans, id_type, id_arg, id_brh, num_emp_benef, mois_salaire) VALUES (''2026-04-30'', 10, 2, 1, 4, 1, ''2026-04-01'')',
    'employee bank branch');
CALL sewing_city_tests.t_expect_error('facture: order already invoiced',
    'CALL sewing_city.sp_facturer_commande(1, ''USD'', 1, 3, ''2026-03-01'', @x)', 'already invoiced');
CALL sewing_city_tests.t_expect_error('facture: cancelled order',
    'INSERT INTO sewing_city.facture (date_facture, num_cmd, id_arg) VALUES (''2026-03-05'', 9, 1)', 'cancelled order');
CALL sewing_city_tests.t_expect_error('facture: not before the order date',
    'INSERT INTO sewing_city.facture (date_facture, num_cmd, id_arg) VALUES (''2026-01-01'', 8, 1)', 'before the order date');
CALL sewing_city_tests.t_expect_error('facture: issued by the sales department only',
    'INSERT INTO sewing_city.facture (date_facture, num_cmd, id_arg, num_emp_vendeur) VALUES (''2026-03-25'', 8, 1, 5)', 'sales department');
CALL sewing_city_tests.t_expect_error('facture: sale documents have 2 copies',
    'INSERT INTO sewing_city.facture (date_facture, num_cmd, id_arg, nb_copies) VALUES (''2026-03-25'', 8, 1, 1)', 'ck_facture_copies');
CALL sewing_city_tests.t_expect_error('facture_ligne: product must be in the order',
    'INSERT INTO sewing_city.facture_ligne (num_facture, num_prd, qte, prix_unitaire) VALUES (1, 4, 1, 950)', 'not part of the invoiced order');
CALL sewing_city_tests.t_expect_error('facture_ligne: total cannot drop below paid amount',
    'DELETE FROM sewing_city.facture_ligne WHERE num_facture = 1 AND num_prd = 1', 'lower than the amount already paid');
CALL sewing_city_tests.t_expect_error('commande: quantity must be > 0',
    'INSERT INTO sewing_city.commande_produit (num_cmd, num_prd, qte) VALUES (8, 6, 0)', 'ck_commande_produit_qte');
CALL sewing_city_tests.t_expect_error('commande: inactive product refused',
    'CALL sewing_city.sp_ajouter_produit_commande(8, 15, 1, NULL)', 'no longer active');
CALL sewing_city_tests.t_expect_error('commande: delivered order is closed',
    'CALL sewing_city.sp_ajouter_produit_commande(1, 5, 1, NULL)', 'delivered or cancelled');
CALL sewing_city_tests.t_expect_error('commande: invoiced order cannot be cancelled',
    'CALL sewing_city.sp_changer_statut_commande(5, ''ANNULEE'')', 'already closed');
CALL sewing_city_tests.t_expect_error('commande: unknown client',
    'CALL sewing_city.sp_creer_commande(1, ''2026-03-01'', NULL, @x)', 'foreign key constraint fails');
CALL sewing_city_tests.t_expect_error('XT partition: a client cannot also be an employee',
    'INSERT INTO sewing_city.employe (num_emp, prenom_pere_emp, datenais_emp, num_spec, id_dept, date_embauche, salaire_base, id_arg_salaire) VALUES (17, ''X'', ''1990-01-01'', 2, 4, ''2020-01-01'', 500, 1)',
    'fk_employe_personne');
CALL sewing_city_tests.t_expect_error('employe: at least 16 at hiring',
    'CALL sewing_city.sp_ajouter_employe(''Test'', ''Jeune'', NULL, NULL, 1, ''P'', ''2012-01-01'', 2, 4, ''2026-01-01'', 300, ''USD'', NULL, NULL, @x)',
    'at least 16');
CALL sewing_city_tests.t_expect_error('employe: bank branch and account go together',
    'CALL sewing_city.sp_ajouter_employe(''Test'', ''Compte'', NULL, NULL, 1, ''P'', ''1990-01-01'', 2, 4, ''2026-01-01'', 300, ''USD'', 1, NULL, @x)',
    'ck_employe_compte');
CALL sewing_city_tests.t_expect_error('personne: invalid e-mail',
    'CALL sewing_city.sp_ajouter_client(''Test'', ''Mail'', NULL, ''not-an-email'', 1, @x)', 'ck_personne_email');
CALL sewing_city_tests.t_expect_error('personne: invalid phone',
    'CALL sewing_city.sp_ajouter_client(''Test'', ''Phone'', ''06-abc'', NULL, 1, @x)', 'ck_personne_phone');
CALL sewing_city_tests.t_expect_error('personne: e-mail is unique',
    'CALL sewing_city.sp_ajouter_client(''Test'', ''Dup'', NULL, ''fatima.ali@mail.example'', 1, @x)', 'uq_personne_email');
CALL sewing_city_tests.t_expect_error('production: not enough raw material',
    'CALL sewing_city.sp_enregistrer_production(5, 8, 3, ''2026-03-25'', JSON_ARRAY(JSON_OBJECT(''num_mat'', 12, ''qte'', 21)), NULL, @x)',
    'not enough raw material');
CALL sewing_city_tests.t_expect_error('production: employees cannot declare more pieces than produced',
    'CALL sewing_city.sp_enregistrer_production(5, 8, 3, ''2026-03-25'', NULL, JSON_ARRAY(JSON_OBJECT(''num_emp'', 5, ''qte'', 4)), @x)',
    'exceed the produced quantity');
CALL sewing_city_tests.t_expect_error('reference: cannot delete a used country',
    'DELETE FROM sewing_city.pays WHERE num_pays = 1', 'fk_province_pays');
CALL sewing_city_tests.t_expect_error('argent: ISO code format',
    'INSERT INTO sewing_city.argent (code_arg, desc_arg) VALUES (''us'', ''bad'')', 'ck_argent_code');

-- Data entry procedures (used by the web interface)
CALL sewing_city_tests.t_expect_error('commande complete: at least one product',
    'CALL sewing_city.sp_creer_commande_complete(17, ''2026-03-25'', NULL, JSON_ARRAY(), @x)', 'at least one product');
CALL sewing_city_tests.t_expect_error('commande complete: same product twice',
    'CALL sewing_city.sp_creer_commande_complete(17, ''2026-03-25'', NULL, ''[{"num_prd":5,"qte":1},{"num_prd":5,"qte":2}]'', @x)', 'appears twice');
CALL sewing_city_tests.t_expect_error('commande complete: inactive product rolls everything back',
    'CALL sewing_city.sp_creer_commande_complete(17, ''2026-03-25'', ''rollback test'', ''[{"num_prd":5,"qte":1},{"num_prd":15,"qte":1}]'', @x)', 'no longer active');
CALL sewing_city_tests.t_assert('commande complete: failed order left nothing behind',
    (SELECT COUNT(*) FROM commande WHERE remarque = 'rollback test') = 0, NULL);
CALL sewing_city_tests.t_expect_error('retirer produit: not on an invoiced order',
    'CALL sewing_city.sp_retirer_produit_commande(2, 12)', 'invoiced order');
CALL sewing_city_tests.t_expect_error('retirer produit: an order keeps one product',
    'CALL sewing_city.sp_retirer_produit_commande(8, 5)', 'at least one product');
CALL sewing_city_tests.t_expect_error('modifier client: only clients',
    'CALL sewing_city.sp_modifier_client(1, ''A'', ''B'', NULL, NULL, 1)', 'unknown client');
CALL sewing_city_tests.t_expect_error('rue: name required',
    'CALL sewing_city.sp_ajouter_rue(''  '', 1, @x)', 'street name is required');
CALL sewing_city_tests.t_expect_error('produit: price cannot be negative',
    'CALL sewing_city.sp_ajouter_produit(''Test'', 1, 4, 1, 2, -1, @x)', 'ck_produit_prix');
CALL sewing_city_tests.t_expect_error('affecter fournisseur: must be a supplier',
    'CALL sewing_city.sp_affecter_fournisseur(8, 17)', 'foreign key constraint fails');

-- HR, purchasing, reference lists
CALL sewing_city_tests.t_expect_error('employe: unknown employee',
    'CALL sewing_city.sp_modifier_employe(17, ''A'', ''B'', NULL, NULL, 1, ''P'', ''1990-01-01'', 2, 4, ''2020-01-01'', 500, ''USD'', NULL, NULL, TRUE)', 'unknown employee');
CALL sewing_city_tests.t_expect_error('employe: still at least 16 when edited',
    'CALL sewing_city.sp_modifier_employe(5, ''Samir'', ''Abdallah'', NULL, NULL, 7, ''Hassan'', ''2015-01-01'', 2, 4, ''2026-01-01'', 650, ''USD'', 1, ''NB-100005'', TRUE)', 'at least 16');
CALL sewing_city_tests.t_expect_error('employe: account needs a branch',
    'CALL sewing_city.sp_modifier_employe(5, ''Samir'', ''Abdallah'', NULL, NULL, 7, ''Hassan'', ''1975-05-17'', 2, 4, ''2006-06-01'', 650, ''USD'', NULL, ''NB-100005'', TRUE)', 'ck_employe_compte');
CALL sewing_city_tests.t_expect_error('livraison: at least one line',
    'CALL sewing_city.sp_enregistrer_livraison(13, NULL, ''USD'', NULL, 2, JSON_ARRAY(), @x)', 'at least one raw material');
CALL sewing_city_tests.t_expect_error('livraison: same material twice',
    'CALL sewing_city.sp_enregistrer_livraison(13, NULL, ''USD'', NULL, 2, ''[{"num_mat":1,"qte":1,"prix_unitaire":1},{"num_mat":1,"qte":2,"prix_unitaire":1}]'', @x)', 'appears twice');
CALL sewing_city_tests.t_expect_error('livraison: quantity must be positive (rolled back)',
    'CALL sewing_city.sp_enregistrer_livraison(13, NULL, ''USD'', NULL, 2, ''[{"num_mat":1,"qte":0,"prix_unitaire":1}]'', @x)', 'ck_bon_livraison_ligne_qte');
CALL sewing_city_tests.t_assert('livraison: failed delivery left nothing behind',
    (SELECT COUNT(*) FROM bon_livraison) = 5, NULL);
CALL sewing_city_tests.t_expect_error('reference: system department cannot be renamed',
    'CALL sewing_city.sp_reference_renommer(''departement'', 3, ''Commercial'', NULL)', 'cannot be renamed');
CALL sewing_city_tests.t_expect_error('reference: used value cannot be deleted',
    'CALL sewing_city.sp_reference_supprimer(''couleur'', 1)', 'foreign key constraint fails');
CALL sewing_city_tests.t_expect_error('reference: USD cannot be deleted',
    'CALL sewing_city.sp_reference_supprimer(''argent'', 1)', 'cannot be deleted');
CALL sewing_city_tests.t_expect_error('reference: unknown list',
    'CALL sewing_city.sp_reference_ajouter(''utilisateur'', ''x'', NULL, NULL, @x)', 'unknown list');

-- Web accounts and versioning
CALL sewing_city_tests.t_expect_error('utilisateur: login format',
    'INSERT INTO sewing_city.utilisateur (login, nom_affiche, role, mot_de_passe_hash) VALUES (''Bad Login!'', ''X'', ''VENTE'', ''h'')',
    'ck_utilisateur_login');
CALL sewing_city_tests.t_expect_error('utilisateur: unknown role',
    'INSERT INTO sewing_city.utilisateur (login, nom_affiche, role, mot_de_passe_hash) VALUES (''test.role'', ''X'', ''PATRON'', ''h'')',
    'role');
CALL sewing_city_tests.t_expect_error('utilisateur: one account per employee',
    'INSERT INTO sewing_city.utilisateur (login, nom_affiche, role, mot_de_passe_hash, num_emp) VALUES (''dup.a'', ''A'', ''VENTE'', ''h'', 3), (''dup.b'', ''B'', ''VENTE'', ''h'', 3)',
    'uq_utilisateur_employe');
CALL sewing_city_tests.t_assert('version: installed version recorded',
    (SELECT COUNT(*) FROM version_schema WHERE type_operation = 'INSTALL') = 1, NULL);
CALL sewing_city_tests.t_assert('audit: records @app_user when set',
    (SELECT COUNT(*) FROM journal_audit WHERE utilisateur IS NULL OR utilisateur = '') = 0, NULL);

-- -----------------------------------------------------------------------------
-- SECURITY
-- -----------------------------------------------------------------------------
CALL sewing_city_tests.t_assert('security: owner account exists and cannot log in',
    (SELECT account_locked FROM mysql.user WHERE user = 'sc_owner' AND host = 'localhost') = 'Y', NULL);
CALL sewing_city_tests.t_assert('security: every routine is owned by sc_owner',
    (SELECT COUNT(*) FROM information_schema.routines
      WHERE routine_schema = 'sewing_city' AND definer <> 'sc_owner@localhost') = 0, NULL);
CALL sewing_city_tests.t_assert('security: every trigger is owned by sc_owner',
    (SELECT COUNT(*) FROM information_schema.triggers
      WHERE trigger_schema = 'sewing_city' AND definer <> 'sc_owner@localhost') = 0, NULL);
CALL sewing_city_tests.t_assert('security: every view is owned by sc_owner (SQL SECURITY DEFINER)',
    (SELECT COUNT(*) FROM information_schema.views
      WHERE table_schema = 'sewing_city' AND (definer <> 'sc_owner@localhost' OR security_type <> 'DEFINER')) = 0, NULL);
CALL sewing_city_tests.t_assert('security: owner has no global privileges',
    (SELECT COUNT(*) FROM information_schema.user_privileges
      WHERE grantee = '''sc_owner''@''localhost''' AND privilege_type <> 'USAGE') = 0, NULL);
CALL sewing_city_tests.t_assert('security: read-only role cannot read password hashes / security log',
    (SELECT COUNT(*) FROM information_schema.table_privileges
      WHERE grantee IN ('''sc_lecture''@''%''', '''sc_vente''@''%''', '''sc_achat''@''%''', '''sc_comptable''@''%''')
        AND table_name IN ('utilisateur', 'journal_connexion')) = 0
    AND (SELECT COUNT(*) FROM information_schema.schema_privileges
      WHERE grantee IN ('''sc_lecture''@''%''', '''sc_vente''@''%''', '''sc_achat''@''%''', '''sc_comptable''@''%''')
        AND privilege_type = 'SELECT') = 0, NULL);
CALL sewing_city_tests.t_assert('security: read-only role still reads the business tables and views',
    (SELECT COUNT(*) FROM information_schema.table_privileges
      WHERE grantee = '''sc_lecture''@''%''' AND table_name IN ('paiement', 'v_facture_situation')) = 2, NULL);
CALL sewing_city_tests.t_assert('security: web application runs only the procedures it uses',
    (SELECT COUNT(*) FROM information_schema.schema_privileges
      WHERE grantee = '''sc_application''@''%''' AND privilege_type = 'EXECUTE') = 0
    AND (SELECT COUNT(*) FROM mysql.procs_priv WHERE user = 'sc_application') = 28
    AND (SELECT COUNT(*) FROM mysql.procs_priv WHERE user = 'sc_application'
          AND routine_name IN ('sp_purger_journaux', 'sp_creer_commande')) = 0, NULL);
CALL sewing_city_tests.t_assert('security: web application cannot change the audit log',
    (SELECT COUNT(*) FROM information_schema.table_privileges
      WHERE grantee = '''sc_application''@''%''' AND table_name = 'journal_audit') = 0, NULL);
CALL sewing_city_tests.t_assert('security: audit log records the real MySQL session user',
    (SELECT COUNT(*) FROM journal_audit WHERE utilisateur LIKE '%@%') = (SELECT COUNT(*) FROM journal_audit), NULL);
CALL sewing_city_tests.t_expect_error('security: audit log entries cannot be modified',
    'UPDATE sewing_city.journal_audit SET utilisateur = ''someone else'' WHERE id_audit = 1', 'never be modified');
CALL sewing_city_tests.t_expect_error('security: recent audit log entries cannot be deleted',
    'DELETE FROM sewing_city.journal_audit WHERE id_audit = 1', 'kept at least 365 days');
INSERT INTO journal_connexion (login, evenement) VALUES ('test.purge', 'ECHEC');
CALL sewing_city_tests.t_expect_error('security: security log entries cannot be modified',
    'UPDATE sewing_city.journal_connexion SET login = ''x'' WHERE login = ''test.purge''', 'never be modified');
CALL sewing_city_tests.t_expect_error('security: recent security log entries cannot be deleted',
    'DELETE FROM sewing_city.journal_connexion WHERE login = ''test.purge''', 'kept at least 365 days');
CALL sewing_city_tests.t_expect_error('security: logs are kept at least 365 days',
    'CALL sewing_city.sp_purger_journaux(30, @x)', 'at least 365 days');
CALL sp_purger_journaux(365, @purged);
CALL sewing_city_tests.t_assert('security: purge keeps every recent entry', @purged = 0, NULL);
CALL sewing_city_tests.t_assert('security: migrations are recorded',
    (SELECT COUNT(*) FROM migration_appliquee WHERE nom_fichier = '001_journal_audit_utilisateur.sql') = 1, NULL);

-- Failed procedures must have rolled back completely (no orphan production / person)
CALL sewing_city_tests.t_assert('rollback: failed production left nothing behind',
    (SELECT COUNT(*) FROM production WHERE num_cmd = 8) = 0, NULL);
CALL sewing_city_tests.t_assert('rollback: failed employee left no orphan person',
    (SELECT COUNT(*) FROM personne WHERE prenom_pers = 'Test') = 0, NULL);

-- -----------------------------------------------------------------------------
-- REPORT
-- -----------------------------------------------------------------------------
SELECT IF(ok, 'PASS', 'FAIL') AS resultat, test, IF(ok, '', detail) AS detail
FROM sewing_city_tests.resultat ORDER BY id;

SELECT CONCAT(SUM(ok), ' / ', COUNT(*), ' tests passed') AS bilan FROM sewing_city_tests.resultat;

CALL sewing_city_tests.t_finish();

-- Only reached when every test passed
DROP DATABASE sewing_city_tests;
SELECT 'ALL TESTS PASSED' AS statut;
