-- =============================================================================
--  SEWING CITY - 08_roles_security.sql
--  MySQL roles: one per department, one read-only, one for the web
--  application. Least privilege:
--    * the security tables (utilisateur = password hashes, journal_connexion)
--      are readable only by sc_admin and sc_application;
--    * the web application can only run the procedures it uses;
--    * nobody but sc_admin can change the audit logs (and the logs refuse
--      changes anyway, see 03_triggers.sql).
--  Users are NOT created here (no passwords in a public repository).
--  Idempotent: re-run by scripts/upgrade.sh; it also removes the broader
--  grants of earlier versions.
--  Requires a MySQL account allowed to CREATE ROLE / GRANT (e.g. root).
-- =============================================================================

USE sewing_city;
SET NAMES utf8mb4 COLLATE utf8mb4_0900_ai_ci;

CREATE ROLE IF NOT EXISTS sc_admin, sc_vente, sc_achat, sc_production, sc_comptable, sc_lecture, sc_application;

-- -----------------------------------------------------------------------------
-- Helpers (temporary, dropped at the end of this script)
-- -----------------------------------------------------------------------------
DROP PROCEDURE IF EXISTS sc_tmp_exec;
DROP PROCEDURE IF EXISTS sc_tmp_revoke;
DROP PROCEDURE IF EXISTS sc_tmp_grant_select;

DELIMITER $$

CREATE PROCEDURE sc_tmp_exec(IN p_sql TEXT)
BEGIN
    SET @sc_tmp_sql = p_sql;
    PREPARE sc_tmp_stmt FROM @sc_tmp_sql;
    EXECUTE sc_tmp_stmt;
    DEALLOCATE PREPARE sc_tmp_stmt;
END$$

-- REVOKE that does nothing when the privilege was never granted
CREATE PROCEDURE sc_tmp_revoke(IN p_sql TEXT)
BEGIN
    DECLARE CONTINUE HANDLER FOR 1141, 1147, 1403 BEGIN END;   -- no such grant
    CALL sc_tmp_exec(p_sql);
END$$

-- SELECT on every table and view EXCEPT the security tables
CREATE PROCEDURE sc_tmp_grant_select(IN p_role VARCHAR(32))
BEGIN
    DECLARE v_done BOOLEAN DEFAULT FALSE;
    DECLARE v_name VARCHAR(64);
    DECLARE cur CURSOR FOR
        SELECT TABLE_NAME FROM information_schema.TABLES
        WHERE TABLE_SCHEMA = 'sewing_city'
          AND TABLE_NAME NOT IN ('utilisateur', 'journal_connexion');
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = TRUE;

    -- earlier versions granted SELECT on the whole schema
    CALL sc_tmp_revoke(CONCAT('REVOKE SELECT ON sewing_city.* FROM ', p_role));
    CALL sc_tmp_revoke(CONCAT('REVOKE SELECT ON sewing_city.utilisateur FROM ', p_role));
    CALL sc_tmp_revoke(CONCAT('REVOKE SELECT ON sewing_city.journal_connexion FROM ', p_role));

    OPEN cur;
    lecture: LOOP
        FETCH cur INTO v_name;
        IF v_done THEN LEAVE lecture; END IF;
        CALL sc_tmp_exec(CONCAT('GRANT SELECT ON sewing_city.`', v_name, '` TO ', p_role));
    END LOOP;
    CLOSE cur;
END$$

DELIMITER ;

-- -----------------------------------------------------------------------------
-- Administration (DBA): everything on this database
-- -----------------------------------------------------------------------------
GRANT ALL PRIVILEGES ON sewing_city.* TO sc_admin;

-- -----------------------------------------------------------------------------
-- Read-only (reporting, management) - no access to the security tables
-- -----------------------------------------------------------------------------
CALL sc_tmp_grant_select('sc_lecture');

-- -----------------------------------------------------------------------------
-- Sales department: clients, orders, invoices, client payments
-- -----------------------------------------------------------------------------
CALL sc_tmp_grant_select('sc_vente');
GRANT INSERT, UPDATE ON sewing_city.personne         TO sc_vente;
GRANT INSERT, UPDATE ON sewing_city.client           TO sc_vente;
GRANT INSERT, UPDATE ON sewing_city.commande         TO sc_vente;
GRANT INSERT, UPDATE, DELETE ON sewing_city.commande_produit TO sc_vente;
GRANT EXECUTE ON PROCEDURE sewing_city.sp_ajouter_client            TO sc_vente;
GRANT EXECUTE ON PROCEDURE sewing_city.sp_creer_commande            TO sc_vente;
GRANT EXECUTE ON PROCEDURE sewing_city.sp_ajouter_produit_commande  TO sc_vente;
GRANT EXECUTE ON PROCEDURE sewing_city.sp_changer_statut_commande   TO sc_vente;
GRANT EXECUTE ON PROCEDURE sewing_city.sp_facturer_commande         TO sc_vente;
GRANT EXECUTE ON PROCEDURE sewing_city.sp_enregistrer_paiement      TO sc_vente;

-- -----------------------------------------------------------------------------
-- Purchasing department: suppliers, raw materials, delivery notes
-- -----------------------------------------------------------------------------
CALL sc_tmp_grant_select('sc_achat');
GRANT INSERT, UPDATE ON sewing_city.personne            TO sc_achat;
GRANT INSERT, UPDATE ON sewing_city.fournisseur         TO sc_achat;
GRANT INSERT, UPDATE ON sewing_city.matiere_premiere    TO sc_achat;
GRANT INSERT, UPDATE ON sewing_city.marque              TO sc_achat;
GRANT INSERT, UPDATE ON sewing_city.bon_livraison       TO sc_achat;
GRANT INSERT, UPDATE, DELETE ON sewing_city.bon_livraison_ligne TO sc_achat;
GRANT UPDATE (num_frs) ON sewing_city.commande          TO sc_achat;
GRANT EXECUTE ON PROCEDURE sewing_city.sp_ajouter_fournisseur TO sc_achat;

-- -----------------------------------------------------------------------------
-- Production workshop (no money, no personal data)
-- -----------------------------------------------------------------------------
GRANT SELECT ON sewing_city.v_produit           TO sc_production;
GRANT SELECT ON sewing_city.v_commande_detail   TO sc_production;
GRANT SELECT ON sewing_city.v_stock_matiere     TO sc_production;
GRANT SELECT ON sewing_city.v_production_detail TO sc_production;
GRANT SELECT, INSERT ON sewing_city.production         TO sc_production;
GRANT SELECT, INSERT ON sewing_city.production_matiere TO sc_production;
GRANT SELECT, INSERT ON sewing_city.employe_production TO sc_production;
GRANT EXECUTE ON PROCEDURE sewing_city.sp_enregistrer_production  TO sc_production;
GRANT EXECUTE ON PROCEDURE sewing_city.sp_changer_statut_commande TO sc_production;

-- -----------------------------------------------------------------------------
-- Accounting: payments, bank, salaries, employees
-- -----------------------------------------------------------------------------
CALL sc_tmp_grant_select('sc_comptable');
GRANT INSERT, UPDATE ON sewing_city.paiement             TO sc_comptable;
GRANT INSERT         ON sewing_city.transaction_bancaire TO sc_comptable;
GRANT INSERT, UPDATE ON sewing_city.personne             TO sc_comptable;
GRANT INSERT, UPDATE ON sewing_city.employe              TO sc_comptable;
GRANT INSERT, UPDATE ON sewing_city.banque               TO sc_comptable;
GRANT INSERT, UPDATE ON sewing_city.branche              TO sc_comptable;
GRANT EXECUTE ON PROCEDURE sewing_city.sp_ajouter_employe      TO sc_comptable;
GRANT EXECUTE ON PROCEDURE sewing_city.sp_enregistrer_paiement TO sc_comptable;
GRANT EXECUTE ON PROCEDURE sewing_city.sp_payer_fournisseur    TO sc_comptable;
GRANT EXECUTE ON PROCEDURE sewing_city.sp_deposer_paiements    TO sc_comptable;
GRANT EXECUTE ON PROCEDURE sewing_city.sp_payer_salaires       TO sc_comptable;

-- -----------------------------------------------------------------------------
-- Web application account (sc_web). It reads the data, manages its own user
-- accounts, and writes business data ONLY through the procedures below, which
-- enforce the business rules. Which employee may use which procedure (payroll
-- and bank operations: Accounting / Admin only) is checked by the web
-- application's roles; every money operation is written to the audit log.
-- It can never write a table directly, change or purge the logs, or alter the
-- schema.
-- -----------------------------------------------------------------------------
CALL sc_tmp_revoke('REVOKE EXECUTE ON sewing_city.* FROM sc_application');   -- version 1.0 granted all
GRANT SELECT ON sewing_city.* TO sc_application;
GRANT INSERT, UPDATE ON sewing_city.utilisateur       TO sc_application;
GRANT INSERT         ON sewing_city.journal_connexion TO sc_application;
GRANT INSERT, UPDATE ON sewing_city.entreprise        TO sc_application;
GRANT EXECUTE ON PROCEDURE sewing_city.sp_ajouter_client           TO sc_application;
GRANT EXECUTE ON PROCEDURE sewing_city.sp_modifier_client          TO sc_application;
GRANT EXECUTE ON PROCEDURE sewing_city.sp_ajouter_rue              TO sc_application;
GRANT EXECUTE ON PROCEDURE sewing_city.sp_ajouter_modele           TO sc_application;
GRANT EXECUTE ON PROCEDURE sewing_city.sp_ajouter_produit          TO sc_application;
GRANT EXECUTE ON PROCEDURE sewing_city.sp_modifier_produit         TO sc_application;
GRANT EXECUTE ON PROCEDURE sewing_city.sp_creer_commande_complete  TO sc_application;
GRANT EXECUTE ON PROCEDURE sewing_city.sp_ajouter_produit_commande TO sc_application;
GRANT EXECUTE ON PROCEDURE sewing_city.sp_retirer_produit_commande TO sc_application;
GRANT EXECUTE ON PROCEDURE sewing_city.sp_changer_statut_commande  TO sc_application;
GRANT EXECUTE ON PROCEDURE sewing_city.sp_affecter_fournisseur     TO sc_application;
GRANT EXECUTE ON PROCEDURE sewing_city.sp_facturer_commande        TO sc_application;
GRANT EXECUTE ON PROCEDURE sewing_city.sp_enregistrer_paiement     TO sc_application;
-- human resources, purchasing, production, bank (screens added in 1.0)
GRANT EXECUTE ON PROCEDURE sewing_city.sp_ajouter_employe          TO sc_application;
GRANT EXECUTE ON PROCEDURE sewing_city.sp_modifier_employe         TO sc_application;
GRANT EXECUTE ON PROCEDURE sewing_city.sp_ajouter_fournisseur      TO sc_application;
GRANT EXECUTE ON PROCEDURE sewing_city.sp_modifier_fournisseur     TO sc_application;
GRANT EXECUTE ON PROCEDURE sewing_city.sp_ajouter_matiere          TO sc_application;
GRANT EXECUTE ON PROCEDURE sewing_city.sp_modifier_matiere         TO sc_application;
GRANT EXECUTE ON PROCEDURE sewing_city.sp_enregistrer_livraison    TO sc_application;
GRANT EXECUTE ON PROCEDURE sewing_city.sp_enregistrer_production   TO sc_application;
GRANT EXECUTE ON PROCEDURE sewing_city.sp_deposer_paiements        TO sc_application;
GRANT EXECUTE ON PROCEDURE sewing_city.sp_payer_salaires           TO sc_application;
GRANT EXECUTE ON PROCEDURE sewing_city.sp_payer_fournisseur        TO sc_application;
GRANT EXECUTE ON PROCEDURE sewing_city.sp_reference_ajouter        TO sc_application;
GRANT EXECUTE ON PROCEDURE sewing_city.sp_reference_renommer       TO sc_application;
GRANT EXECUTE ON PROCEDURE sewing_city.sp_reference_supprimer      TO sc_application;
GRANT EXECUTE ON FUNCTION  sewing_city.fn_nom_complet              TO sc_application;
-- never granted to the web application: sp_purger_journaux (logs), and the
-- older single-step procedures it does not use (sp_creer_commande)

DROP PROCEDURE sc_tmp_grant_select;
DROP PROCEDURE sc_tmp_revoke;
DROP PROCEDURE sc_tmp_exec;

-- -----------------------------------------------------------------------------
-- Example (run manually, choose your own strong password):
--
--   CREATE USER 'vendeur1'@'localhost' IDENTIFIED BY '<strong password>'
--          FAILED_LOGIN_ATTEMPTS 5 PASSWORD_LOCK_TIME 1;
--   GRANT sc_vente TO 'vendeur1'@'localhost';
--   SET DEFAULT ROLE sc_vente TO 'vendeur1'@'localhost';
-- -----------------------------------------------------------------------------
