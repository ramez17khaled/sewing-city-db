-- =============================================================================
--  SEWING CITY - 05_procedures.sql
--  Stored procedures implementing the business processes (the "rules
--  traitement") of the project. Each one runs in its own transaction and rolls
--  back completely on error.
-- =============================================================================

USE sewing_city;
SET NAMES utf8mb4 COLLATE utf8mb4_0900_ai_ci;

DROP PROCEDURE IF EXISTS sp_ajouter_client;
DROP PROCEDURE IF EXISTS sp_ajouter_fournisseur;
DROP PROCEDURE IF EXISTS sp_ajouter_employe;
DROP PROCEDURE IF EXISTS sp_creer_commande;
DROP PROCEDURE IF EXISTS sp_ajouter_produit_commande;
DROP PROCEDURE IF EXISTS sp_changer_statut_commande;
DROP PROCEDURE IF EXISTS sp_enregistrer_production;
DROP PROCEDURE IF EXISTS sp_facturer_commande;
DROP PROCEDURE IF EXISTS sp_enregistrer_paiement;
DROP PROCEDURE IF EXISTS sp_payer_fournisseur;
DROP PROCEDURE IF EXISTS sp_deposer_paiements;
DROP PROCEDURE IF EXISTS sp_payer_salaires;
DROP PROCEDURE IF EXISTS sp_ajouter_rue;
DROP PROCEDURE IF EXISTS sp_modifier_client;
DROP PROCEDURE IF EXISTS sp_ajouter_modele;
DROP PROCEDURE IF EXISTS sp_ajouter_produit;
DROP PROCEDURE IF EXISTS sp_modifier_produit;
DROP PROCEDURE IF EXISTS sp_creer_commande_complete;
DROP PROCEDURE IF EXISTS sp_retirer_produit_commande;
DROP PROCEDURE IF EXISTS sp_affecter_fournisseur;
DROP PROCEDURE IF EXISTS sp_purger_journaux;
DROP PROCEDURE IF EXISTS sp_modifier_employe;
DROP PROCEDURE IF EXISTS sp_modifier_fournisseur;
DROP PROCEDURE IF EXISTS sp_ajouter_matiere;
DROP PROCEDURE IF EXISTS sp_modifier_matiere;
DROP PROCEDURE IF EXISTS sp_enregistrer_livraison;
DROP PROCEDURE IF EXISTS sp_reference_ajouter;
DROP PROCEDURE IF EXISTS sp_reference_renommer;
DROP PROCEDURE IF EXISTS sp_reference_supprimer;

DELIMITER $$

-- -----------------------------------------------------------------------------
-- People: create the Personne row and its sub-type row in one go
-- -----------------------------------------------------------------------------
CREATE DEFINER = 'sc_owner'@'localhost' PROCEDURE sp_ajouter_client(
    IN  p_prenom   VARCHAR(25),
    IN  p_nom      VARCHAR(25),
    IN  p_phone    VARCHAR(20),
    IN  p_email    VARCHAR(50),
    IN  p_num_rue  INT UNSIGNED,
    OUT p_num_client INT UNSIGNED)
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;
    START TRANSACTION;
        INSERT INTO personne (prenom_pers, nom_pers, phone_pers, email_pers, num_rue, type_pers)
        VALUES (p_prenom, p_nom, p_phone, p_email, p_num_rue, 'CLIENT');
        SET p_num_client = LAST_INSERT_ID();
        INSERT INTO client (num_client) VALUES (p_num_client);
    COMMIT;
END$$

CREATE DEFINER = 'sc_owner'@'localhost' PROCEDURE sp_ajouter_fournisseur(
    IN  p_prenom          VARCHAR(25),
    IN  p_nom             VARCHAR(25),
    IN  p_phone           VARCHAR(20),
    IN  p_email           VARCHAR(50),
    IN  p_num_rue         INT UNSIGNED,
    IN  p_raison_sociale  VARCHAR(60),
    OUT p_num_frs         INT UNSIGNED)
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;
    START TRANSACTION;
        INSERT INTO personne (prenom_pers, nom_pers, phone_pers, email_pers, num_rue, type_pers)
        VALUES (p_prenom, p_nom, p_phone, p_email, p_num_rue, 'FOURNISSEUR');
        SET p_num_frs = LAST_INSERT_ID();
        INSERT INTO fournisseur (num_frs, raison_sociale) VALUES (p_num_frs, p_raison_sociale);
    COMMIT;
END$$

CREATE DEFINER = 'sc_owner'@'localhost' PROCEDURE sp_ajouter_employe(
    IN  p_prenom        VARCHAR(25),
    IN  p_nom           VARCHAR(25),
    IN  p_phone         VARCHAR(20),
    IN  p_email         VARCHAR(50),
    IN  p_num_rue       INT UNSIGNED,
    IN  p_prenom_pere   VARCHAR(25),
    IN  p_date_nais     DATE,
    IN  p_num_spec      TINYINT UNSIGNED,
    IN  p_id_dept       SMALLINT UNSIGNED,
    IN  p_date_embauche DATE,
    IN  p_salaire       DECIMAL(15,2),
    IN  p_devise        CHAR(3),
    IN  p_id_brh        INT UNSIGNED,
    IN  p_num_compte    VARCHAR(30),
    OUT p_num_emp       INT UNSIGNED)
BEGIN
    DECLARE v_id_arg TINYINT UNSIGNED DEFAULT fn_id_argent(p_devise);
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

    IF v_id_arg IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Unknown currency code';
    END IF;

    START TRANSACTION;
        INSERT INTO personne (prenom_pers, nom_pers, phone_pers, email_pers, num_rue, type_pers)
        VALUES (p_prenom, p_nom, p_phone, p_email, p_num_rue, 'EMPLOYE');
        SET p_num_emp = LAST_INSERT_ID();
        INSERT INTO employe (num_emp, prenom_pere_emp, datenais_emp, num_spec, id_dept,
                             date_embauche, salaire_base, id_arg_salaire, id_brh, num_compte)
        VALUES (p_num_emp, p_prenom_pere, p_date_nais, p_num_spec, p_id_dept,
                p_date_embauche, p_salaire, v_id_arg, p_id_brh, p_num_compte);
    COMMIT;
END$$

-- -----------------------------------------------------------------------------
-- 1. A client places an order
-- -----------------------------------------------------------------------------
CREATE DEFINER = 'sc_owner'@'localhost' PROCEDURE sp_creer_commande(
    IN  p_num_client INT UNSIGNED,
    IN  p_date_cmd   DATE,
    IN  p_remarque   VARCHAR(255),
    OUT p_num_cmd    INT UNSIGNED)
BEGIN
    INSERT INTO commande (date_cmd, num_client, remarque)
    VALUES (COALESCE(p_date_cmd, CURDATE()), p_num_client, p_remarque);
    SET p_num_cmd = LAST_INSERT_ID();
END$$

-- Adds a product to an order (adds to the quantity if already present)
CREATE DEFINER = 'sc_owner'@'localhost' PROCEDURE sp_ajouter_produit_commande(
    IN p_num_cmd          INT UNSIGNED,
    IN p_num_prd          SMALLINT UNSIGNED,
    IN p_qte              SMALLINT UNSIGNED,
    IN p_caracteristiques VARCHAR(255))
BEGIN
    INSERT INTO commande_produit (num_cmd, num_prd, qte, caracteristiques)
    VALUES (p_num_cmd, p_num_prd, p_qte, p_caracteristiques) AS nouv
    ON DUPLICATE KEY UPDATE
        qte = commande_produit.qte + nouv.qte,
        caracteristiques = COALESCE(nouv.caracteristiques, commande_produit.caracteristiques);
END$$

-- Order workflow: EN_ATTENTE -> EN_PRODUCTION -> PRETE -> LIVREE (or ANNULEE)
CREATE DEFINER = 'sc_owner'@'localhost' PROCEDURE sp_changer_statut_commande(
    IN p_num_cmd INT UNSIGNED,
    IN p_statut  VARCHAR(20))
BEGIN
    DECLARE v_actuel VARCHAR(20);
    SELECT statut INTO v_actuel FROM commande WHERE num_cmd = p_num_cmd;

    IF v_actuel IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Order: unknown order';
    END IF;
    IF v_actuel IN ('LIVREE','ANNULEE') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Order: order is already closed';
    END IF;
    IF p_statut = 'ANNULEE' AND EXISTS (SELECT 1 FROM facture WHERE num_cmd = p_num_cmd) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Order: cannot cancel an invoiced order';
    END IF;

    UPDATE commande SET statut = p_statut WHERE num_cmd = p_num_cmd;
END$$

-- -----------------------------------------------------------------------------
-- 2. Production: the tailors sew the product using raw materials.
--    p_matieres  : JSON array  [{"num_mat": 1, "qte": 2.5}, ...]
--    p_employes  : JSON array  [{"num_emp": 7, "qte": 3}, ...]
-- -----------------------------------------------------------------------------
CREATE DEFINER = 'sc_owner'@'localhost' PROCEDURE sp_enregistrer_production(
    IN  p_num_prd   SMALLINT UNSIGNED,
    IN  p_num_cmd   INT UNSIGNED,
    IN  p_qte       SMALLINT UNSIGNED,
    IN  p_date      DATE,
    IN  p_matieres  JSON,
    IN  p_employes  JSON,
    OUT p_num_prod  INT UNSIGNED)
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

    START TRANSACTION;
        INSERT INTO production (date_prod, num_prd, num_cmd, qte_produite)
        VALUES (COALESCE(p_date, CURDATE()), p_num_prd, p_num_cmd, p_qte);
        SET p_num_prod = LAST_INSERT_ID();

        INSERT INTO production_matiere (num_prod, num_mat, qte)
        SELECT p_num_prod, jt.num_mat, jt.qte
        FROM JSON_TABLE(COALESCE(p_matieres, JSON_ARRAY()), '$[*]'
             COLUMNS (num_mat SMALLINT UNSIGNED PATH '$.num_mat',
                      qte     DECIMAL(12,3)     PATH '$.qte')) AS jt;

        INSERT INTO employe_production (num_emp, num_prod, qte)
        SELECT jt.num_emp, p_num_prod, jt.qte
        FROM JSON_TABLE(COALESCE(p_employes, JSON_ARRAY()), '$[*]'
             COLUMNS (num_emp INT UNSIGNED      PATH '$.num_emp',
                      qte     SMALLINT UNSIGNED PATH '$.qte')) AS jt;

        IF p_num_cmd IS NOT NULL THEN
            UPDATE commande SET statut = 'EN_PRODUCTION'
            WHERE num_cmd = p_num_cmd AND statut = 'EN_ATTENTE';
        END IF;
    COMMIT;
END$$

-- -----------------------------------------------------------------------------
-- 3. Sale: the sales department issues the invoice (2 copies) from the order.
--    Prices come from the catalogue (USD) multiplied by p_taux_usd
--    (1 for a USD invoice, LBP-per-USD rate for an LBP invoice).
-- -----------------------------------------------------------------------------
CREATE DEFINER = 'sc_owner'@'localhost' PROCEDURE sp_facturer_commande(
    IN  p_num_cmd         INT UNSIGNED,
    IN  p_devise          CHAR(3),
    IN  p_taux_usd        DECIMAL(22,12),
    IN  p_num_emp_vendeur INT UNSIGNED,
    IN  p_date            DATE,
    OUT p_num_facture     INT UNSIGNED)
BEGIN
    DECLARE v_id_arg TINYINT UNSIGNED DEFAULT fn_id_argent(p_devise);
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

    IF v_id_arg IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Unknown currency code';
    END IF;
    IF p_taux_usd IS NULL OR p_taux_usd <= 0 OR (UPPER(p_devise) = 'USD' AND p_taux_usd <> 1) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Invoice: invalid USD exchange rate';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM commande_produit WHERE num_cmd = p_num_cmd) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Invoice: the order has no products';
    END IF;
    IF EXISTS (SELECT 1 FROM facture WHERE num_cmd = p_num_cmd) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Invoice: this order is already invoiced';
    END IF;

    START TRANSACTION;
        INSERT INTO facture (date_facture, num_cmd, id_arg, num_emp_vendeur)
        VALUES (COALESCE(p_date, CURDATE()), p_num_cmd, v_id_arg, p_num_emp_vendeur);
        SET p_num_facture = LAST_INSERT_ID();

        INSERT INTO facture_ligne (num_facture, num_prd, qte, prix_unitaire)
        SELECT p_num_facture, cp.num_prd, cp.qte, ROUND(p.prix_unitaire * p_taux_usd, 2)
        FROM commande_produit cp
        JOIN produit p ON p.num_prd = cp.num_prd
        WHERE cp.num_cmd = p_num_cmd;

        UPDATE commande SET statut = 'LIVREE' WHERE num_cmd = p_num_cmd;
    COMMIT;
END$$

-- -----------------------------------------------------------------------------
-- 4. Client payment (once or in instalments, cash / cheque..., USD / LBP)
--    p_taux_change = invoice-currency units for 1 unit of the payment currency
--    (NULL -> 1 when the payment is in the invoice currency).
-- -----------------------------------------------------------------------------
CREATE DEFINER = 'sc_owner'@'localhost' PROCEDURE sp_enregistrer_paiement(
    IN  p_num_facture INT UNSIGNED,
    IN  p_montant     DECIMAL(15,2),
    IN  p_devise      CHAR(3),
    IN  p_taux_change DECIMAL(22,12),
    IN  p_mode        VARCHAR(10),
    IN  p_num_emp     INT UNSIGNED,
    IN  p_date        DATE,
    IN  p_desc        VARCHAR(100),
    OUT p_num_paie    INT UNSIGNED)
BEGIN
    DECLARE v_id_arg TINYINT UNSIGNED DEFAULT fn_id_argent(p_devise);

    IF v_id_arg IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Unknown currency code';
    END IF;

    INSERT INTO paiement (montant_paie, date_paie, desc_paie, mode_paie, id_arg, taux_change,
                          num_facture, num_emp)
    VALUES (p_montant, COALESCE(p_date, CURDATE()), p_desc, p_mode, v_id_arg,
            COALESCE(p_taux_change, 1), p_num_facture, p_num_emp);
    SET p_num_paie = LAST_INSERT_ID();
END$$

-- -----------------------------------------------------------------------------
-- 5. Payment delivered to a supplier (the supplier receipt), paid by bank
--    transfer from a given branch: creates the bank transaction too.
-- -----------------------------------------------------------------------------
CREATE DEFINER = 'sc_owner'@'localhost' PROCEDURE sp_payer_fournisseur(
    IN  p_num_frs   INT UNSIGNED,
    IN  p_montant   DECIMAL(15,2),
    IN  p_devise    CHAR(3),
    IN  p_mode      VARCHAR(10),
    IN  p_num_emp   INT UNSIGNED,
    IN  p_id_brh    INT UNSIGNED,
    IN  p_date      DATE,
    IN  p_desc      VARCHAR(100),
    OUT p_num_paie  INT UNSIGNED)
BEGIN
    DECLARE v_id_arg   TINYINT UNSIGNED DEFAULT fn_id_argent(p_devise);
    DECLARE v_num_trans INT UNSIGNED DEFAULT NULL;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

    IF v_id_arg IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Unknown currency code';
    END IF;

    START TRANSACTION;
        IF p_id_brh IS NOT NULL THEN
            INSERT INTO transaction_bancaire (date_trans, valeur_trans, id_type, id_arg, id_brh, reference)
            VALUES (COALESCE(p_date, CURDATE()), p_montant, fn_id_type_transaction('PAIEMENT_FRS'),
                    v_id_arg, p_id_brh, CONCAT('SUP-', p_num_frs));
            SET v_num_trans = LAST_INSERT_ID();
        END IF;

        INSERT INTO paiement (montant_paie, date_paie, desc_paie, mode_paie, id_arg, taux_change,
                              num_frs, num_emp, num_trans)
        VALUES (p_montant, COALESCE(p_date, CURDATE()), p_desc, p_mode, v_id_arg, 1,
                p_num_frs, p_num_emp, v_num_trans);
        SET p_num_paie = LAST_INSERT_ID();
    COMMIT;
END$$

-- -----------------------------------------------------------------------------
-- 6. The money received from clients is transferred to the company bank:
--    one deposit transaction per currency for all client payments up to
--    p_date that are not deposited yet.
-- -----------------------------------------------------------------------------
CREATE DEFINER = 'sc_owner'@'localhost' PROCEDURE sp_deposer_paiements(
    IN  p_id_brh        INT UNSIGNED,
    IN  p_date          DATE,
    OUT p_nb_transactions INT)
BEGIN
    DECLARE v_fini   BOOLEAN DEFAULT FALSE;
    DECLARE v_id_arg TINYINT UNSIGNED;
    DECLARE v_total  DECIMAL(15,2);
    DECLARE v_date   DATE DEFAULT COALESCE(p_date, CURDATE());
    DECLARE cur CURSOR FOR
        SELECT id_arg, SUM(montant_paie)
        FROM paiement
        WHERE num_facture IS NOT NULL AND num_trans IS NULL AND date_paie <= v_date
        GROUP BY id_arg;
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_fini = TRUE;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

    SET p_nb_transactions = 0;
    START TRANSACTION;
        OPEN cur;
        lecture: LOOP
            FETCH cur INTO v_id_arg, v_total;
            IF v_fini THEN LEAVE lecture; END IF;

            INSERT INTO transaction_bancaire (date_trans, valeur_trans, id_type, id_arg, id_brh, reference)
            VALUES (v_date, v_total, fn_id_type_transaction('DEPOT_CLIENT'), v_id_arg, p_id_brh,
                    CONCAT('DEPOSIT-', DATE_FORMAT(v_date, '%Y%m%d')));

            UPDATE paiement
               SET num_trans = LAST_INSERT_ID()
             WHERE num_facture IS NOT NULL AND num_trans IS NULL
               AND date_paie <= v_date AND id_arg = v_id_arg;

            SET p_nb_transactions = p_nb_transactions + 1;
        END LOOP;
        CLOSE cur;
    COMMIT;
END$$

-- -----------------------------------------------------------------------------
-- 7. Salaries are sent by bank transfer to each employee's own account.
--    Pays every active employee who has an account and has not been paid
--    for that month yet (safe to run twice).
-- -----------------------------------------------------------------------------
CREATE DEFINER = 'sc_owner'@'localhost' PROCEDURE sp_payer_salaires(
    IN  p_mois       DATE,
    IN  p_date_virement DATE,
    OUT p_nb_virements INT)
BEGIN
    DECLARE v_mois DATE DEFAULT DATE_SUB(p_mois, INTERVAL DAY(p_mois) - 1 DAY);
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

    START TRANSACTION;
        INSERT INTO transaction_bancaire (date_trans, valeur_trans, id_type, id_arg, id_brh,
                                          num_emp_benef, mois_salaire, reference)
        SELECT COALESCE(p_date_virement, CURDATE()), e.salaire_base,
               fn_id_type_transaction('SALAIRE'), e.id_arg_salaire, e.id_brh,
               e.num_emp, v_mois, CONCAT('SAL-', DATE_FORMAT(v_mois, '%Y%m'), '-', e.num_emp)
        FROM employe e
        WHERE e.actif = TRUE
          AND e.id_brh IS NOT NULL
          AND e.date_embauche <= LAST_DAY(v_mois)
          AND NOT EXISTS (SELECT 1 FROM transaction_bancaire t
                          WHERE t.num_emp_benef = e.num_emp AND t.mois_salaire = v_mois);
        SET p_nb_virements = ROW_COUNT();
    COMMIT;
END$$

-- =============================================================================
-- DATA ENTRY (used by the web interface: the application account has no
-- direct write access to these tables, every change goes through here)
-- =============================================================================

-- Street of a city: returns the existing one or creates it
CREATE DEFINER = 'sc_owner'@'localhost' PROCEDURE sp_ajouter_rue(
    IN  p_nom_rue VARCHAR(50),
    IN  p_num_vil SMALLINT UNSIGNED,
    OUT p_num_rue INT UNSIGNED)
BEGIN
    SET p_nom_rue = TRIM(p_nom_rue);
    IF p_nom_rue IS NULL OR p_nom_rue = '' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Street: the street name is required';
    END IF;
    SET p_num_rue = NULL;
    SELECT num_rue INTO p_num_rue FROM rue WHERE num_vil = p_num_vil AND nom_rue = p_nom_rue;
    IF p_num_rue IS NULL THEN
        INSERT INTO rue (nom_rue, num_vil) VALUES (p_nom_rue, p_num_vil);
        SET p_num_rue = LAST_INSERT_ID();
    END IF;
END$$

-- Contact details of a client
CREATE DEFINER = 'sc_owner'@'localhost' PROCEDURE sp_modifier_client(
    IN p_num_client INT UNSIGNED,
    IN p_prenom     VARCHAR(25),
    IN p_nom        VARCHAR(25),
    IN p_phone      VARCHAR(20),
    IN p_email      VARCHAR(50),
    IN p_num_rue    INT UNSIGNED)
BEGIN
    IF NOT EXISTS (SELECT 1 FROM client WHERE num_client = p_num_client) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Customer: unknown client';
    END IF;
    UPDATE personne
       SET prenom_pers = TRIM(p_prenom), nom_pers = TRIM(p_nom),
           phone_pers = NULLIF(TRIM(p_phone), ''), email_pers = NULLIF(TRIM(p_email), ''),
           num_rue = p_num_rue
     WHERE num_pers = p_num_client AND type_pers = 'CLIENT';
END$$

CREATE DEFINER = 'sc_owner'@'localhost' PROCEDURE sp_ajouter_modele(
    IN  p_nom     VARCHAR(30),
    IN  p_remarque VARCHAR(100),
    OUT p_num_mod SMALLINT UNSIGNED)
BEGIN
    INSERT INTO modele (nom_mod, remq_mod) VALUES (TRIM(p_nom), NULLIF(TRIM(p_remarque), ''));
    SET p_num_mod = LAST_INSERT_ID();
END$$

-- Catalogue products
CREATE DEFINER = 'sc_owner'@'localhost' PROCEDURE sp_ajouter_produit(
    IN  p_nom      VARCHAR(40),
    IN  p_num_mod  SMALLINT UNSIGNED,
    IN  p_num_grp  TINYINT UNSIGNED,
    IN  p_num_catg TINYINT UNSIGNED,
    IN  p_num_coul TINYINT UNSIGNED,
    IN  p_prix     DECIMAL(12,2),
    OUT p_num_prd  SMALLINT UNSIGNED)
BEGIN
    INSERT INTO produit (nom_prd, num_mod, num_grp, num_catg, num_coul, prix_unitaire)
    VALUES (TRIM(p_nom), p_num_mod, p_num_grp, p_num_catg, p_num_coul, p_prix);
    SET p_num_prd = LAST_INSERT_ID();
END$$

-- Invoices keep their own prices: changing the catalogue never changes an invoice
CREATE DEFINER = 'sc_owner'@'localhost' PROCEDURE sp_modifier_produit(
    IN p_num_prd  SMALLINT UNSIGNED,
    IN p_nom      VARCHAR(40),
    IN p_num_mod  SMALLINT UNSIGNED,
    IN p_num_grp  TINYINT UNSIGNED,
    IN p_num_catg TINYINT UNSIGNED,
    IN p_num_coul TINYINT UNSIGNED,
    IN p_prix     DECIMAL(12,2),
    IN p_actif    BOOLEAN)
BEGIN
    IF NOT EXISTS (SELECT 1 FROM produit WHERE num_prd = p_num_prd) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Product: unknown product';
    END IF;
    UPDATE produit
       SET nom_prd = TRIM(p_nom), num_mod = p_num_mod, num_grp = p_num_grp, num_catg = p_num_catg,
           num_coul = p_num_coul, prix_unitaire = p_prix, actif = p_actif
     WHERE num_prd = p_num_prd;
END$$

-- Order with all its lines in one transaction.
--   p_lignes : JSON array [{"num_prd": 1, "qte": 2, "caracteristiques": "Taille M"}, ...]
CREATE DEFINER = 'sc_owner'@'localhost' PROCEDURE sp_creer_commande_complete(
    IN  p_num_client INT UNSIGNED,
    IN  p_date_cmd   DATE,
    IN  p_remarque   VARCHAR(255),
    IN  p_lignes     JSON,
    OUT p_num_cmd    INT UNSIGNED)
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

    IF p_lignes IS NULL OR JSON_LENGTH(p_lignes) = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Order: add at least one product';
    END IF;
    IF (SELECT COUNT(*) FROM JSON_TABLE(p_lignes, '$[*]' COLUMNS (num_prd INT PATH '$.num_prd')) jt)
       <> (SELECT COUNT(DISTINCT num_prd) FROM JSON_TABLE(p_lignes, '$[*]' COLUMNS (num_prd INT PATH '$.num_prd')) jt) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Order: the same product appears twice (change its quantity instead)';
    END IF;

    START TRANSACTION;
        INSERT INTO commande (date_cmd, num_client, remarque)
        VALUES (COALESCE(p_date_cmd, CURDATE()), p_num_client, NULLIF(TRIM(p_remarque), ''));
        SET p_num_cmd = LAST_INSERT_ID();

        INSERT INTO commande_produit (num_cmd, num_prd, qte, caracteristiques)
        SELECT p_num_cmd, jt.num_prd, jt.qte, NULLIF(TRIM(jt.caracteristiques), '')
        FROM JSON_TABLE(p_lignes, '$[*]'
             COLUMNS (num_prd          SMALLINT UNSIGNED PATH '$.num_prd',
                      qte              SMALLINT UNSIGNED PATH '$.qte',
                      caracteristiques VARCHAR(255)      PATH '$.caracteristiques')) AS jt;
    COMMIT;
END$$

-- Removes a product from an order that is not invoiced / closed yet
CREATE DEFINER = 'sc_owner'@'localhost' PROCEDURE sp_retirer_produit_commande(
    IN p_num_cmd INT UNSIGNED,
    IN p_num_prd SMALLINT UNSIGNED)
BEGIN
    IF (SELECT statut FROM commande WHERE num_cmd = p_num_cmd) IN ('LIVREE','ANNULEE')
       OR EXISTS (SELECT 1 FROM facture WHERE num_cmd = p_num_cmd) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Order: cannot change a delivered, cancelled or invoiced order';
    END IF;
    IF (SELECT COUNT(*) FROM commande_produit WHERE num_cmd = p_num_cmd) <= 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Order: an order keeps at least one product (cancel the order instead)';
    END IF;
    DELETE FROM commande_produit WHERE num_cmd = p_num_cmd AND num_prd = p_num_prd;
    IF ROW_COUNT() = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Order: this product is not in the order';
    END IF;
END$$

-- Purchasing department: supplier of the raw materials for an order
CREATE DEFINER = 'sc_owner'@'localhost' PROCEDURE sp_affecter_fournisseur(
    IN p_num_cmd INT UNSIGNED,
    IN p_num_frs INT UNSIGNED)
BEGIN
    IF (SELECT statut FROM commande WHERE num_cmd = p_num_cmd) IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Order: unknown order';
    END IF;
    UPDATE commande SET num_frs = p_num_frs WHERE num_cmd = p_num_cmd;
END$$

-- =============================================================================
-- HUMAN RESOURCES
-- =============================================================================

-- Employee record (contact, department, salary, salary account, active flag)
CREATE DEFINER = 'sc_owner'@'localhost' PROCEDURE sp_modifier_employe(
    IN p_num_emp       INT UNSIGNED,
    IN p_prenom        VARCHAR(25),
    IN p_nom           VARCHAR(25),
    IN p_phone         VARCHAR(20),
    IN p_email         VARCHAR(50),
    IN p_num_rue       INT UNSIGNED,
    IN p_prenom_pere   VARCHAR(25),
    IN p_date_nais     DATE,
    IN p_num_spec      TINYINT UNSIGNED,
    IN p_id_dept       SMALLINT UNSIGNED,
    IN p_date_embauche DATE,
    IN p_salaire       DECIMAL(15,2),
    IN p_devise        CHAR(3),
    IN p_id_brh        INT UNSIGNED,
    IN p_num_compte    VARCHAR(30),
    IN p_actif         BOOLEAN)
BEGIN
    DECLARE v_id_arg TINYINT UNSIGNED DEFAULT fn_id_argent(p_devise);
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

    IF NOT EXISTS (SELECT 1 FROM employe WHERE num_emp = p_num_emp) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Employee: unknown employee';
    END IF;
    IF v_id_arg IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Unknown currency code';
    END IF;

    START TRANSACTION;
        UPDATE personne
           SET prenom_pers = TRIM(p_prenom), nom_pers = TRIM(p_nom),
               phone_pers = NULLIF(TRIM(p_phone), ''), email_pers = NULLIF(TRIM(p_email), ''),
               num_rue = p_num_rue
         WHERE num_pers = p_num_emp AND type_pers = 'EMPLOYE';
        UPDATE employe
           SET prenom_pere_emp = TRIM(p_prenom_pere), datenais_emp = p_date_nais, num_spec = p_num_spec,
               id_dept = p_id_dept, date_embauche = p_date_embauche, salaire_base = p_salaire,
               id_arg_salaire = v_id_arg, id_brh = p_id_brh, num_compte = NULLIF(TRIM(p_num_compte), ''),
               actif = p_actif
         WHERE num_emp = p_num_emp;
    COMMIT;
END$$

-- =============================================================================
-- PURCHASING
-- =============================================================================

CREATE DEFINER = 'sc_owner'@'localhost' PROCEDURE sp_modifier_fournisseur(
    IN p_num_frs        INT UNSIGNED,
    IN p_prenom         VARCHAR(25),
    IN p_nom            VARCHAR(25),
    IN p_phone          VARCHAR(20),
    IN p_email          VARCHAR(50),
    IN p_num_rue        INT UNSIGNED,
    IN p_raison_sociale VARCHAR(60))
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;
    IF NOT EXISTS (SELECT 1 FROM fournisseur WHERE num_frs = p_num_frs) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Supplier: unknown supplier';
    END IF;
    START TRANSACTION;
        UPDATE personne
           SET prenom_pers = TRIM(p_prenom), nom_pers = TRIM(p_nom),
               phone_pers = NULLIF(TRIM(p_phone), ''), email_pers = NULLIF(TRIM(p_email), ''),
               num_rue = p_num_rue
         WHERE num_pers = p_num_frs AND type_pers = 'FOURNISSEUR';
        UPDATE fournisseur SET raison_sociale = NULLIF(TRIM(p_raison_sociale), '') WHERE num_frs = p_num_frs;
    COMMIT;
END$$

CREATE DEFINER = 'sc_owner'@'localhost' PROCEDURE sp_ajouter_matiere(
    IN  p_nom       VARCHAR(30),
    IN  p_desc      VARCHAR(100),
    IN  p_num_marq  SMALLINT UNSIGNED,
    IN  p_num_unitm TINYINT UNSIGNED,
    IN  p_seuil     DECIMAL(12,3),
    OUT p_num_mat   SMALLINT UNSIGNED)
BEGIN
    INSERT INTO matiere_premiere (nom_mat, desc_mat, num_marq, num_unitm, seuil_alerte)
    VALUES (TRIM(p_nom), NULLIF(TRIM(p_desc), ''), p_num_marq, p_num_unitm, COALESCE(p_seuil, 0));
    SET p_num_mat = LAST_INSERT_ID();
END$$

CREATE DEFINER = 'sc_owner'@'localhost' PROCEDURE sp_modifier_matiere(
    IN p_num_mat   SMALLINT UNSIGNED,
    IN p_nom       VARCHAR(30),
    IN p_desc      VARCHAR(100),
    IN p_num_marq  SMALLINT UNSIGNED,
    IN p_num_unitm TINYINT UNSIGNED,
    IN p_seuil     DECIMAL(12,3))
BEGIN
    IF NOT EXISTS (SELECT 1 FROM matiere_premiere WHERE num_mat = p_num_mat) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Raw material: unknown raw material';
    END IF;
    UPDATE matiere_premiere
       SET nom_mat = TRIM(p_nom), desc_mat = NULLIF(TRIM(p_desc), ''), num_marq = p_num_marq,
           num_unitm = p_num_unitm, seuil_alerte = COALESCE(p_seuil, 0)
     WHERE num_mat = p_num_mat;
END$$

-- Supplier delivery note with its lines (raw materials enter the stock).
--   p_lignes : JSON array [{"num_mat": 1, "qte": 100, "prix_unitaire": 4.5}, ...]
CREATE DEFINER = 'sc_owner'@'localhost' PROCEDURE sp_enregistrer_livraison(
    IN  p_num_frs INT UNSIGNED,
    IN  p_date    DATE,
    IN  p_devise  CHAR(3),
    IN  p_num_cmd INT UNSIGNED,
    IN  p_num_emp INT UNSIGNED,
    IN  p_lignes  JSON,
    OUT p_num_bl  INT UNSIGNED)
BEGIN
    DECLARE v_id_arg TINYINT UNSIGNED DEFAULT fn_id_argent(p_devise);
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

    IF v_id_arg IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Unknown currency code';
    END IF;
    IF p_lignes IS NULL OR JSON_LENGTH(p_lignes) = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Delivery: add at least one raw material';
    END IF;
    IF (SELECT COUNT(*) FROM JSON_TABLE(p_lignes, '$[*]' COLUMNS (m INT PATH '$.num_mat')) jt)
       <> (SELECT COUNT(DISTINCT m) FROM JSON_TABLE(p_lignes, '$[*]' COLUMNS (m INT PATH '$.num_mat')) jt) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Delivery: the same raw material appears twice';
    END IF;

    START TRANSACTION;
        INSERT INTO bon_livraison (date_bl, num_frs, num_cmd, id_arg, num_emp)
        VALUES (COALESCE(p_date, CURDATE()), p_num_frs, p_num_cmd, v_id_arg, p_num_emp);
        SET p_num_bl = LAST_INSERT_ID();
        INSERT INTO bon_livraison_ligne (num_bl, num_mat, qte, prix_unitaire)
        SELECT p_num_bl, jt.num_mat, jt.qte, jt.prix
        FROM JSON_TABLE(p_lignes, '$[*]'
             COLUMNS (num_mat SMALLINT UNSIGNED PATH '$.num_mat',
                      qte     DECIMAL(12,3)     PATH '$.qte',
                      prix    DECIMAL(15,2)     PATH '$.prix_unitaire')) AS jt;
    COMMIT;
END$$

-- =============================================================================
-- REFERENCE LISTS (administration screen). One fixed statement per list.
--   p_type : categorie, couleur, groupe_age, marque, unite_mesure, departement,
--            specialisation, banque, branche, pays, province, ville, argent
--   p_extra : symbole (unite_mesure), telephone (branche), code ISO (argent)
--   p_parent: banque (branche), pays (province), province (ville)
-- Departments used by the business rules can never be renamed or deleted.
-- =============================================================================
CREATE DEFINER = 'sc_owner'@'localhost' PROCEDURE sp_reference_ajouter(
    IN  p_type   VARCHAR(20),
    IN  p_nom    VARCHAR(100),
    IN  p_extra  VARCHAR(100),
    IN  p_parent INT UNSIGNED,
    OUT p_id     INT UNSIGNED)
BEGIN
    SET p_nom = TRIM(p_nom), p_extra = NULLIF(TRIM(p_extra), '');
    IF p_nom IS NULL OR p_nom = '' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Reference: the name is required';
    END IF;
    CASE p_type
        WHEN 'categorie'      THEN INSERT INTO categorie (nom_catg) VALUES (p_nom);
        WHEN 'couleur'        THEN INSERT INTO couleur (nom_coul) VALUES (p_nom);
        WHEN 'groupe_age'     THEN INSERT INTO groupe_age (nom_grp) VALUES (p_nom);
        WHEN 'marque'         THEN INSERT INTO marque (nom_marq) VALUES (p_nom);
        WHEN 'unite_mesure'   THEN INSERT INTO unite_mesure (desc_unitm, symbole) VALUES (p_nom, p_extra);
        WHEN 'departement'    THEN INSERT INTO departement (nom_dept) VALUES (p_nom);
        WHEN 'specialisation' THEN INSERT INTO specialisation (nom_spec) VALUES (p_nom);
        WHEN 'banque'         THEN INSERT INTO banque (nom_bq) VALUES (p_nom);
        WHEN 'branche'        THEN INSERT INTO branche (nom_brh, phone_brh, id_bq) VALUES (p_nom, p_extra, p_parent);
        WHEN 'pays'           THEN INSERT INTO pays (nom_pays) VALUES (p_nom);
        WHEN 'province'       THEN INSERT INTO province (nom_prov, num_pays) VALUES (p_nom, p_parent);
        WHEN 'ville'          THEN INSERT INTO ville (nom_vil, num_prov) VALUES (p_nom, p_parent);
        WHEN 'argent'         THEN INSERT INTO argent (code_arg, desc_arg) VALUES (UPPER(p_extra), p_nom);
        ELSE SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Reference: unknown list';
    END CASE;
    SET p_id = LAST_INSERT_ID();
END$$

CREATE DEFINER = 'sc_owner'@'localhost' PROCEDURE sp_reference_renommer(
    IN p_type  VARCHAR(20),
    IN p_id    INT UNSIGNED,
    IN p_nom   VARCHAR(100),
    IN p_extra VARCHAR(100))
BEGIN
    SET p_nom = TRIM(p_nom), p_extra = NULLIF(TRIM(p_extra), '');
    IF p_nom IS NULL OR p_nom = '' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Reference: the name is required';
    END IF;
    IF p_type = 'departement' AND (SELECT nom_dept FROM departement WHERE id_dept = p_id)
       IN ('Administration', 'Purchasing', 'Sales', 'Production', 'Accounting') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Reference: this department is used by the business rules and cannot be renamed';
    END IF;
    CASE p_type
        WHEN 'categorie'      THEN UPDATE categorie SET nom_catg = p_nom WHERE num_catg = p_id;
        WHEN 'couleur'        THEN UPDATE couleur SET nom_coul = p_nom WHERE num_coul = p_id;
        WHEN 'groupe_age'     THEN UPDATE groupe_age SET nom_grp = p_nom WHERE num_grp = p_id;
        WHEN 'marque'         THEN UPDATE marque SET nom_marq = p_nom WHERE num_marq = p_id;
        WHEN 'unite_mesure'   THEN UPDATE unite_mesure SET desc_unitm = p_nom, symbole = COALESCE(p_extra, symbole) WHERE num_unitm = p_id;
        WHEN 'departement'    THEN UPDATE departement SET nom_dept = p_nom WHERE id_dept = p_id;
        WHEN 'specialisation' THEN UPDATE specialisation SET nom_spec = p_nom WHERE num_spec = p_id;
        WHEN 'banque'         THEN UPDATE banque SET nom_bq = p_nom WHERE id_bq = p_id;
        WHEN 'branche'        THEN UPDATE branche SET nom_brh = p_nom, phone_brh = p_extra WHERE id_brh = p_id;
        WHEN 'pays'           THEN UPDATE pays SET nom_pays = p_nom WHERE num_pays = p_id;
        WHEN 'province'       THEN UPDATE province SET nom_prov = p_nom WHERE num_prov = p_id;
        WHEN 'ville'          THEN UPDATE ville SET nom_vil = p_nom WHERE num_vil = p_id;
        WHEN 'argent'         THEN UPDATE argent SET desc_arg = p_nom WHERE id_arg = p_id;   -- the ISO code never changes
        ELSE SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Reference: unknown list';
    END CASE;
END$$

-- Deletes an unused value (a value still used is refused by the foreign keys)
CREATE DEFINER = 'sc_owner'@'localhost' PROCEDURE sp_reference_supprimer(
    IN p_type VARCHAR(20),
    IN p_id   INT UNSIGNED)
BEGIN
    IF p_type = 'departement' AND (SELECT nom_dept FROM departement WHERE id_dept = p_id)
       IN ('Administration', 'Purchasing', 'Sales', 'Production', 'Accounting') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Reference: this department is used by the business rules and cannot be deleted';
    END IF;
    IF p_type = 'argent' AND (SELECT code_arg FROM argent WHERE id_arg = p_id) IN ('USD', 'LBP') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Reference: USD and LBP cannot be deleted';
    END IF;
    CASE p_type
        WHEN 'categorie'      THEN DELETE FROM categorie WHERE num_catg = p_id;
        WHEN 'couleur'        THEN DELETE FROM couleur WHERE num_coul = p_id;
        WHEN 'groupe_age'     THEN DELETE FROM groupe_age WHERE num_grp = p_id;
        WHEN 'marque'         THEN DELETE FROM marque WHERE num_marq = p_id;
        WHEN 'unite_mesure'   THEN DELETE FROM unite_mesure WHERE num_unitm = p_id;
        WHEN 'departement'    THEN DELETE FROM departement WHERE id_dept = p_id;
        WHEN 'specialisation' THEN DELETE FROM specialisation WHERE num_spec = p_id;
        WHEN 'banque'         THEN DELETE FROM banque WHERE id_bq = p_id;
        WHEN 'branche'        THEN DELETE FROM branche WHERE id_brh = p_id;
        WHEN 'pays'           THEN DELETE FROM pays WHERE num_pays = p_id;
        WHEN 'province'       THEN DELETE FROM province WHERE num_prov = p_id;
        WHEN 'ville'          THEN DELETE FROM ville WHERE num_vil = p_id;
        WHEN 'argent'         THEN DELETE FROM argent WHERE id_arg = p_id;
        ELSE SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Reference: unknown list';
    END CASE;
    IF ROW_COUNT() = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Reference: value not found';
    END IF;
END$$

-- =============================================================================
-- MAINTENANCE (administrators only - not granted to any role)
-- =============================================================================

-- Deletes log entries older than p_jours days (at least 365: the triggers
-- refuse younger entries). Returns the number of deleted rows.
CREATE DEFINER = 'sc_owner'@'localhost' PROCEDURE sp_purger_journaux(
    IN  p_jours     INT,
    OUT p_supprimes INT)
BEGIN
    IF p_jours IS NULL OR p_jours < 365 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Logs are kept at least 365 days';
    END IF;
    DELETE FROM journal_audit     WHERE date_action    < NOW() - INTERVAL p_jours DAY;
    SET p_supprimes = ROW_COUNT();
    DELETE FROM journal_connexion WHERE date_evenement < NOW() - INTERVAL p_jours DAY;
    SET p_supprimes = p_supprimes + ROW_COUNT();
END$$

DELIMITER ;
