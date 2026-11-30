-- =============================================================================
--  SEWING CITY - 03_triggers.sql
--  Integrity rules that cannot be written as CHECK constraints
--  (they read other tables or compare with other rows), plus the audit log.
--  All business errors use SQLSTATE '45000' with a readable message.
--  The audit log records the real MySQL session user (USER(), cannot be
--  faked) and, for the web interface, the login of the web user it set in
--  @app_user: "r.khoury (sc_web@172.18.0.3)".
--  journal_audit and journal_connexion are append-only: no UPDATE ever, and
--  DELETE only for entries older than 365 days (see sp_purger_journaux).
--  Every object is owned by the locked sc_owner account (see 02_functions.sql).
-- =============================================================================

USE sewing_city;
SET NAMES utf8mb4 COLLATE utf8mb4_0900_ai_ci;

DROP TRIGGER IF EXISTS trg_employe_bi;
DROP TRIGGER IF EXISTS trg_employe_bu;
DROP TRIGGER IF EXISTS trg_commande_produit_bi;
DROP TRIGGER IF EXISTS trg_facture_bi;
DROP TRIGGER IF EXISTS trg_facture_bu;
DROP TRIGGER IF EXISTS trg_facture_ligne_bi;
DROP TRIGGER IF EXISTS trg_facture_ligne_bu;
DROP TRIGGER IF EXISTS trg_facture_ligne_bd;
DROP TRIGGER IF EXISTS trg_paiement_bi;
DROP TRIGGER IF EXISTS trg_paiement_bu;
DROP TRIGGER IF EXISTS trg_paiement_bd;
DROP TRIGGER IF EXISTS trg_paiement_ai;
DROP TRIGGER IF EXISTS trg_paiement_au;
DROP TRIGGER IF EXISTS trg_paiement_ad;
DROP TRIGGER IF EXISTS trg_transaction_bi;
DROP TRIGGER IF EXISTS trg_transaction_ai;
DROP TRIGGER IF EXISTS trg_transaction_bd;
DROP TRIGGER IF EXISTS trg_production_matiere_bi;
DROP TRIGGER IF EXISTS trg_production_matiere_bu;
DROP TRIGGER IF EXISTS trg_employe_production_bi;
DROP TRIGGER IF EXISTS trg_employe_production_bu;
DROP TRIGGER IF EXISTS trg_journal_audit_bu;
DROP TRIGGER IF EXISTS trg_journal_audit_bd;
DROP TRIGGER IF EXISTS trg_journal_connexion_bu;
DROP TRIGGER IF EXISTS trg_journal_connexion_bd;

DELIMITER $$

-- -----------------------------------------------------------------------------
-- EMPLOYE : must be at least 16 years old when hired
-- -----------------------------------------------------------------------------
CREATE DEFINER = 'sc_owner'@'localhost' TRIGGER trg_employe_bi BEFORE INSERT ON employe
FOR EACH ROW
BEGIN
    IF fn_age(NEW.datenais_emp, NEW.date_embauche) < 16 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Employee: must be at least 16 years old at hiring date';
    END IF;
END$$

CREATE DEFINER = 'sc_owner'@'localhost' TRIGGER trg_employe_bu BEFORE UPDATE ON employe
FOR EACH ROW
BEGIN
    IF fn_age(NEW.datenais_emp, NEW.date_embauche) < 16 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Employee: must be at least 16 years old at hiring date';
    END IF;
END$$

-- -----------------------------------------------------------------------------
-- COMMANDE_PRODUIT : only active products, not on cancelled / delivered orders
-- -----------------------------------------------------------------------------
CREATE DEFINER = 'sc_owner'@'localhost' TRIGGER trg_commande_produit_bi BEFORE INSERT ON commande_produit
FOR EACH ROW
BEGIN
    IF (SELECT actif FROM produit WHERE num_prd = NEW.num_prd) = FALSE THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Order: this product is no longer active';
    END IF;
    IF (SELECT statut FROM commande WHERE num_cmd = NEW.num_cmd) IN ('LIVREE','ANNULEE') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Order: cannot add products to a delivered or cancelled order';
    END IF;
END$$

-- -----------------------------------------------------------------------------
-- FACTURE : date >= order date, order not cancelled
-- -----------------------------------------------------------------------------
CREATE DEFINER = 'sc_owner'@'localhost' TRIGGER trg_facture_bi BEFORE INSERT ON facture
FOR EACH ROW
BEGIN
    DECLARE v_date_cmd DATE;
    DECLARE v_statut   VARCHAR(20);
    SELECT date_cmd, statut INTO v_date_cmd, v_statut FROM commande WHERE num_cmd = NEW.num_cmd;
    IF v_statut = 'ANNULEE' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Invoice: cannot invoice a cancelled order';
    END IF;
    IF NEW.date_facture < v_date_cmd THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Invoice: invoice date is before the order date';
    END IF;
    IF NEW.num_emp_vendeur IS NOT NULL
       AND (SELECT d.nom_dept FROM employe e JOIN departement d ON d.id_dept = e.id_dept
            WHERE e.num_emp = NEW.num_emp_vendeur) <> 'Sales' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Invoice: the issuing employee must belong to the Sales department';
    END IF;
END$$

CREATE DEFINER = 'sc_owner'@'localhost' TRIGGER trg_facture_bu BEFORE UPDATE ON facture
FOR EACH ROW
BEGIN
    IF NEW.date_facture < (SELECT date_cmd FROM commande WHERE num_cmd = NEW.num_cmd) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Invoice: invoice date is before the order date';
    END IF;
    IF NEW.id_arg <> OLD.id_arg AND EXISTS (SELECT 1 FROM paiement WHERE num_facture = OLD.num_facture) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Invoice: cannot change the currency of an invoice that has payments';
    END IF;
END$$

-- -----------------------------------------------------------------------------
-- FACTURE_LIGNE : product must be in the order; total can never drop below
--                 what has already been paid
-- -----------------------------------------------------------------------------
CREATE DEFINER = 'sc_owner'@'localhost' TRIGGER trg_facture_ligne_bi BEFORE INSERT ON facture_ligne
FOR EACH ROW
BEGIN
    IF NOT EXISTS (SELECT 1
                   FROM facture f
                   JOIN commande_produit cp ON cp.num_cmd = f.num_cmd
                   WHERE f.num_facture = NEW.num_facture AND cp.num_prd = NEW.num_prd) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Invoice: this product is not part of the invoiced order';
    END IF;
END$$

CREATE DEFINER = 'sc_owner'@'localhost' TRIGGER trg_facture_ligne_bu BEFORE UPDATE ON facture_ligne
FOR EACH ROW
BEGIN
    IF fn_total_facture(OLD.num_facture) - OLD.qte * OLD.prix_unitaire + NEW.qte * NEW.prix_unitaire
       < fn_montant_paye(OLD.num_facture) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Invoice: new total would be lower than the amount already paid';
    END IF;
END$$

CREATE DEFINER = 'sc_owner'@'localhost' TRIGGER trg_facture_ligne_bd BEFORE DELETE ON facture_ligne
FOR EACH ROW
BEGIN
    IF fn_total_facture(OLD.num_facture) - OLD.qte * OLD.prix_unitaire < fn_montant_paye(OLD.num_facture) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Invoice: new total would be lower than the amount already paid';
    END IF;
END$$

-- -----------------------------------------------------------------------------
-- PAIEMENT
--  * same currency as the invoice  -> taux_change must be 1
--  * supplier payment              -> taux_change must be 1
--  * client payments can be split (instalments) but never exceed the invoice
--  * payment date >= invoice date
--  * a payment linked to a bank transaction must have the same currency
--  * a payment already deposited at the bank cannot be modified / deleted
-- -----------------------------------------------------------------------------
CREATE DEFINER = 'sc_owner'@'localhost' TRIGGER trg_paiement_bi BEFORE INSERT ON paiement
FOR EACH ROW
BEGIN
    DECLARE v_arg_facture TINYINT UNSIGNED;
    DECLARE v_date_facture DATE;

    IF NEW.num_facture IS NOT NULL THEN
        SELECT id_arg, date_facture INTO v_arg_facture, v_date_facture
        FROM facture WHERE num_facture = NEW.num_facture;

        IF NEW.id_arg = v_arg_facture AND NEW.taux_change <> 1 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Payment: exchange rate must be 1 when paying in the invoice currency';
        END IF;
        IF NEW.date_paie < v_date_facture THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Payment: payment date is before the invoice date';
        END IF;
        IF ROUND(NEW.montant_paie * NEW.taux_change, 2) > fn_reste_a_payer(NEW.num_facture) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Payment: amount exceeds the remaining balance of the invoice';
        END IF;
    ELSEIF NEW.taux_change <> 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Payment: exchange rate must be 1 for a supplier payment';
    END IF;

    IF NEW.num_trans IS NOT NULL
       AND NEW.id_arg <> (SELECT id_arg FROM transaction_bancaire WHERE num_trans = NEW.num_trans) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Payment: currency differs from the bank transaction currency';
    END IF;
END$$

CREATE DEFINER = 'sc_owner'@'localhost' TRIGGER trg_paiement_bu BEFORE UPDATE ON paiement
FOR EACH ROW
BEGIN
    DECLARE v_arg_facture TINYINT UNSIGNED;
    DECLARE v_date_facture DATE;
    DECLARE v_deja_paye DECIMAL(15,2);

    -- Once deposited, only the link to the transaction itself may be set.
    IF OLD.num_trans IS NOT NULL AND (
           NEW.montant_paie <> OLD.montant_paie OR NEW.id_arg <> OLD.id_arg
        OR NEW.taux_change  <> OLD.taux_change  OR NOT (NEW.num_trans <=> OLD.num_trans)
        OR NOT (NEW.num_facture <=> OLD.num_facture) OR NOT (NEW.num_frs <=> OLD.num_frs)) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Payment: already deposited at the bank, cannot be modified';
    END IF;

    IF NEW.num_facture IS NOT NULL THEN
        SELECT id_arg, date_facture INTO v_arg_facture, v_date_facture
        FROM facture WHERE num_facture = NEW.num_facture;

        IF NEW.id_arg = v_arg_facture AND NEW.taux_change <> 1 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Payment: exchange rate must be 1 when paying in the invoice currency';
        END IF;
        IF NEW.date_paie < v_date_facture THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Payment: payment date is before the invoice date';
        END IF;

        SELECT COALESCE(SUM(ROUND(montant_paie * taux_change, 2)), 0) INTO v_deja_paye
        FROM paiement WHERE num_facture = NEW.num_facture AND num_paie <> OLD.num_paie;

        IF v_deja_paye + ROUND(NEW.montant_paie * NEW.taux_change, 2) > fn_total_facture(NEW.num_facture) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Payment: amount exceeds the remaining balance of the invoice';
        END IF;
    ELSEIF NEW.taux_change <> 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Payment: exchange rate must be 1 for a supplier payment';
    END IF;

    IF NEW.num_trans IS NOT NULL
       AND NEW.id_arg <> (SELECT id_arg FROM transaction_bancaire WHERE num_trans = NEW.num_trans) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Payment: currency differs from the bank transaction currency';
    END IF;
END$$

CREATE DEFINER = 'sc_owner'@'localhost' TRIGGER trg_paiement_bd BEFORE DELETE ON paiement
FOR EACH ROW
BEGIN
    IF OLD.num_trans IS NOT NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Payment: already deposited at the bank, cannot be deleted';
    END IF;
END$$

-- Audit log
CREATE DEFINER = 'sc_owner'@'localhost' TRIGGER trg_paiement_ai AFTER INSERT ON paiement
FOR EACH ROW
    INSERT INTO journal_audit (nom_table, operation, cle, utilisateur, nouvelles)
    VALUES ('paiement', 'INSERT', NEW.num_paie, IF(@app_user IS NULL, USER(), CONCAT(@app_user, ' (', USER(), ')')),
            JSON_OBJECT('montant_paie', NEW.montant_paie, 'id_arg', NEW.id_arg,
                        'taux_change', NEW.taux_change, 'num_facture', NEW.num_facture,
                        'num_frs', NEW.num_frs, 'num_emp', NEW.num_emp, 'num_trans', NEW.num_trans))$$

CREATE DEFINER = 'sc_owner'@'localhost' TRIGGER trg_paiement_au AFTER UPDATE ON paiement
FOR EACH ROW
    INSERT INTO journal_audit (nom_table, operation, cle, utilisateur, anciennes, nouvelles)
    VALUES ('paiement', 'UPDATE', NEW.num_paie, IF(@app_user IS NULL, USER(), CONCAT(@app_user, ' (', USER(), ')')),
            JSON_OBJECT('montant_paie', OLD.montant_paie, 'id_arg', OLD.id_arg,
                        'taux_change', OLD.taux_change, 'num_facture', OLD.num_facture,
                        'num_frs', OLD.num_frs, 'num_emp', OLD.num_emp, 'num_trans', OLD.num_trans),
            JSON_OBJECT('montant_paie', NEW.montant_paie, 'id_arg', NEW.id_arg,
                        'taux_change', NEW.taux_change, 'num_facture', NEW.num_facture,
                        'num_frs', NEW.num_frs, 'num_emp', NEW.num_emp, 'num_trans', NEW.num_trans))$$

CREATE DEFINER = 'sc_owner'@'localhost' TRIGGER trg_paiement_ad AFTER DELETE ON paiement
FOR EACH ROW
    INSERT INTO journal_audit (nom_table, operation, cle, utilisateur, anciennes)
    VALUES ('paiement', 'DELETE', OLD.num_paie, IF(@app_user IS NULL, USER(), CONCAT(@app_user, ' (', USER(), ')')),
            JSON_OBJECT('montant_paie', OLD.montant_paie, 'id_arg', OLD.id_arg,
                        'taux_change', OLD.taux_change, 'num_facture', OLD.num_facture,
                        'num_frs', OLD.num_frs, 'num_emp', OLD.num_emp, 'num_trans', OLD.num_trans))$$

-- -----------------------------------------------------------------------------
-- TRANSACTION_BANCAIRE : salary transfers must be outgoing ("SORTIE")
--                        and go to the employee's own bank branch
-- -----------------------------------------------------------------------------
CREATE DEFINER = 'sc_owner'@'localhost' TRIGGER trg_transaction_bi BEFORE INSERT ON transaction_bancaire
FOR EACH ROW
BEGIN
    IF NEW.num_emp_benef IS NOT NULL THEN
        IF (SELECT sens FROM type_transaction WHERE id_type = NEW.id_type) <> 'SORTIE' THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Transaction: a salary transfer must be an outgoing transaction';
        END IF;
        IF NOT (NEW.id_brh <=> (SELECT id_brh FROM employe WHERE num_emp = NEW.num_emp_benef)) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Transaction: salary must be sent to the employee bank branch';
        END IF;
    END IF;
END$$

CREATE DEFINER = 'sc_owner'@'localhost' TRIGGER trg_transaction_ai AFTER INSERT ON transaction_bancaire
FOR EACH ROW
    INSERT INTO journal_audit (nom_table, operation, cle, utilisateur, nouvelles)
    VALUES ('transaction_bancaire', 'INSERT', NEW.num_trans, IF(@app_user IS NULL, USER(), CONCAT(@app_user, ' (', USER(), ')')),
            JSON_OBJECT('date_trans', NEW.date_trans, 'valeur_trans', NEW.valeur_trans,
                        'id_type', NEW.id_type, 'id_arg', NEW.id_arg, 'id_brh', NEW.id_brh,
                        'num_emp_benef', NEW.num_emp_benef))$$

CREATE DEFINER = 'sc_owner'@'localhost' TRIGGER trg_transaction_bd BEFORE DELETE ON transaction_bancaire
FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Transaction: bank transactions cannot be deleted (create a correcting transaction)';
END$$

-- -----------------------------------------------------------------------------
-- PRODUCTION : enough raw material in stock; employees cannot declare more
--              pieces than the quantity produced
-- -----------------------------------------------------------------------------
CREATE DEFINER = 'sc_owner'@'localhost' TRIGGER trg_production_matiere_bi BEFORE INSERT ON production_matiere
FOR EACH ROW
BEGIN
    IF NEW.qte > fn_stock_matiere(NEW.num_mat) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Production: not enough raw material in stock';
    END IF;
END$$

CREATE DEFINER = 'sc_owner'@'localhost' TRIGGER trg_production_matiere_bu BEFORE UPDATE ON production_matiere
FOR EACH ROW
BEGIN
    IF NEW.qte - OLD.qte > fn_stock_matiere(NEW.num_mat) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Production: not enough raw material in stock';
    END IF;
END$$

CREATE DEFINER = 'sc_owner'@'localhost' TRIGGER trg_employe_production_bi BEFORE INSERT ON employe_production
FOR EACH ROW
BEGIN
    IF (SELECT COALESCE(SUM(qte), 0) FROM employe_production WHERE num_prod = NEW.num_prod) + NEW.qte
       > (SELECT qte_produite FROM production WHERE num_prod = NEW.num_prod) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Production: employees pieces exceed the produced quantity';
    END IF;
END$$

CREATE DEFINER = 'sc_owner'@'localhost' TRIGGER trg_employe_production_bu BEFORE UPDATE ON employe_production
FOR EACH ROW
BEGIN
    IF (SELECT COALESCE(SUM(qte), 0) FROM employe_production WHERE num_prod = NEW.num_prod) - OLD.qte + NEW.qte
       > (SELECT qte_produite FROM production WHERE num_prod = NEW.num_prod) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Production: employees pieces exceed the produced quantity';
    END IF;
END$$

-- -----------------------------------------------------------------------------
-- LOGS: append-only (an attacker or a mistake cannot erase the traces)
-- -----------------------------------------------------------------------------
CREATE DEFINER = 'sc_owner'@'localhost' TRIGGER trg_journal_audit_bu BEFORE UPDATE ON journal_audit
FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Audit log: entries can never be modified';
END$$

CREATE DEFINER = 'sc_owner'@'localhost' TRIGGER trg_journal_audit_bd BEFORE DELETE ON journal_audit
FOR EACH ROW
BEGIN
    IF OLD.date_action > NOW() - INTERVAL 365 DAY THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Audit log: entries are kept at least 365 days';
    END IF;
END$$

CREATE DEFINER = 'sc_owner'@'localhost' TRIGGER trg_journal_connexion_bu BEFORE UPDATE ON journal_connexion
FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Security log: entries can never be modified';
END$$

CREATE DEFINER = 'sc_owner'@'localhost' TRIGGER trg_journal_connexion_bd BEFORE DELETE ON journal_connexion
FOR EACH ROW
BEGIN
    IF OLD.date_evenement > NOW() - INTERVAL 365 DAY THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Security log: entries are kept at least 365 days';
    END IF;
END$$

DELIMITER ;
