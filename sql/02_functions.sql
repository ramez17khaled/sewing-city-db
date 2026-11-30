-- =============================================================================
--  SEWING CITY - 02_functions.sql
--  Stored functions used by triggers, views and procedures.
-- =============================================================================

USE sewing_city;
SET NAMES utf8mb4 COLLATE utf8mb4_0900_ai_ci;

-- -----------------------------------------------------------------------------
-- Owner of every function, procedure, trigger and view (their DEFINER).
-- It cannot log in (ACCOUNT LOCK) and only has data rights on this database:
-- the routines no longer run with root's full server privileges, and keep
-- working if the root account is renamed or its password changed.
-- -----------------------------------------------------------------------------
CREATE USER IF NOT EXISTS 'sc_owner'@'localhost' ACCOUNT LOCK;
ALTER USER 'sc_owner'@'localhost' ACCOUNT LOCK;
GRANT SELECT, INSERT, UPDATE, DELETE, EXECUTE, TRIGGER ON sewing_city.* TO 'sc_owner'@'localhost';

DROP FUNCTION IF EXISTS fn_total_facture;
DROP FUNCTION IF EXISTS fn_montant_paye;
DROP FUNCTION IF EXISTS fn_reste_a_payer;
DROP FUNCTION IF EXISTS fn_stock_matiere;
DROP FUNCTION IF EXISTS fn_nom_complet;
DROP FUNCTION IF EXISTS fn_age;
DROP FUNCTION IF EXISTS fn_id_argent;
DROP FUNCTION IF EXISTS fn_id_type_transaction;

DELIMITER $$

-- Total amount of an invoice (in the invoice currency)
CREATE DEFINER = 'sc_owner'@'localhost' FUNCTION fn_total_facture(p_num_facture INT UNSIGNED)
RETURNS DECIMAL(15,2)
READS SQL DATA
BEGIN
    DECLARE v_total DECIMAL(15,2);
    SELECT COALESCE(SUM(qte * prix_unitaire), 0) INTO v_total
    FROM facture_ligne
    WHERE num_facture = p_num_facture;
    RETURN v_total;
END$$

-- Amount already paid on an invoice, converted into the invoice currency
CREATE DEFINER = 'sc_owner'@'localhost' FUNCTION fn_montant_paye(p_num_facture INT UNSIGNED)
RETURNS DECIMAL(15,2)
READS SQL DATA
BEGIN
    DECLARE v_paye DECIMAL(15,2);
    SELECT COALESCE(SUM(ROUND(montant_paie * taux_change, 2)), 0) INTO v_paye
    FROM paiement
    WHERE num_facture = p_num_facture;
    RETURN v_paye;
END$$

-- Remaining amount to pay on an invoice
CREATE DEFINER = 'sc_owner'@'localhost' FUNCTION fn_reste_a_payer(p_num_facture INT UNSIGNED)
RETURNS DECIMAL(15,2)
READS SQL DATA
BEGIN
    RETURN fn_total_facture(p_num_facture) - fn_montant_paye(p_num_facture);
END$$

-- Current stock of a raw material = delivered quantities - quantities used
CREATE DEFINER = 'sc_owner'@'localhost' FUNCTION fn_stock_matiere(p_num_mat SMALLINT UNSIGNED)
RETURNS DECIMAL(12,3)
READS SQL DATA
BEGIN
    DECLARE v_entree DECIMAL(12,3);
    DECLARE v_sortie DECIMAL(12,3);
    SELECT COALESCE(SUM(qte), 0) INTO v_entree FROM bon_livraison_ligne WHERE num_mat = p_num_mat;
    SELECT COALESCE(SUM(qte), 0) INTO v_sortie FROM production_matiere  WHERE num_mat = p_num_mat;
    RETURN v_entree - v_sortie;
END$$

-- "First-name Last-name" of a person
CREATE DEFINER = 'sc_owner'@'localhost' FUNCTION fn_nom_complet(p_num_pers INT UNSIGNED)
RETURNS VARCHAR(51)
READS SQL DATA
BEGIN
    DECLARE v_nom VARCHAR(51);
    SELECT CONCAT(prenom_pers, ' ', nom_pers) INTO v_nom FROM personne WHERE num_pers = p_num_pers;
    RETURN v_nom;
END$$

-- Age in full years at a given date (today when p_a_la_date is NULL)
CREATE DEFINER = 'sc_owner'@'localhost' FUNCTION fn_age(p_date_naissance DATE, p_a_la_date DATE)
RETURNS INT
NO SQL
BEGIN
    RETURN TIMESTAMPDIFF(YEAR, p_date_naissance, COALESCE(p_a_la_date, CURDATE()));
END$$

-- id_arg of a currency code ('USD', 'LBP'...) - NULL if unknown
CREATE DEFINER = 'sc_owner'@'localhost' FUNCTION fn_id_argent(p_code CHAR(3))
RETURNS TINYINT UNSIGNED
READS SQL DATA
BEGIN
    DECLARE v_id TINYINT UNSIGNED;
    SELECT id_arg INTO v_id FROM argent WHERE code_arg = UPPER(p_code);
    RETURN v_id;
END$$

-- id_type of a transaction type code - NULL if unknown
CREATE DEFINER = 'sc_owner'@'localhost' FUNCTION fn_id_type_transaction(p_code VARCHAR(20))
RETURNS TINYINT UNSIGNED
READS SQL DATA
BEGIN
    DECLARE v_id TINYINT UNSIGNED;
    SELECT id_type INTO v_id FROM type_transaction WHERE code_type = p_code;
    RETURN v_id;
END$$

DELIMITER ;
