-- =============================================================================
--  SEWING CITY - 01_schema.sql
--  Tables, primary keys, foreign keys, CHECK / UNIQUE constraints and indexes.
--  Implements the MLD (Modèle Logique de Données) of the project, plus the few
--  columns needed to make the business rules work (see docs/mld_mapping.md).
--
--  Delete policy: ON DELETE RESTRICT everywhere (business / accounting data
--  must never disappear silently). Deactivate rows with `actif = 0` instead.
-- =============================================================================

USE sewing_city;
SET NAMES utf8mb4 COLLATE utf8mb4_0900_ai_ci;

SET FOREIGN_KEY_CHECKS = 0;

-- -----------------------------------------------------------------------------
-- 1. ADDRESSES : Pays -> Province -> Ville -> Rue
-- -----------------------------------------------------------------------------
CREATE TABLE pays (
    num_pays    TINYINT UNSIGNED  NOT NULL AUTO_INCREMENT,
    nom_pays    VARCHAR(30)       NOT NULL,
    CONSTRAINT pk_pays      PRIMARY KEY (num_pays),
    CONSTRAINT uq_pays_nom  UNIQUE (nom_pays)
) ENGINE=InnoDB COMMENT='Pays (Num_Pays, Nom_Pays)';

CREATE TABLE province (
    num_prov    SMALLINT UNSIGNED NOT NULL AUTO_INCREMENT,
    nom_prov    VARCHAR(30)       NOT NULL,
    num_pays    TINYINT UNSIGNED  NOT NULL,
    CONSTRAINT pk_province      PRIMARY KEY (num_prov),
    CONSTRAINT uq_province_nom  UNIQUE (num_pays, nom_prov),
    CONSTRAINT fk_province_pays FOREIGN KEY (num_pays) REFERENCES pays (num_pays)
) ENGINE=InnoDB COMMENT='Province (Num_Prov, Nom_Prov, #Num_Pays) - association "situe"';

CREATE TABLE ville (
    num_vil     SMALLINT UNSIGNED NOT NULL AUTO_INCREMENT,
    nom_vil     VARCHAR(30)       NOT NULL,
    num_prov    SMALLINT UNSIGNED NOT NULL,
    CONSTRAINT pk_ville          PRIMARY KEY (num_vil),
    CONSTRAINT uq_ville_nom      UNIQUE (num_prov, nom_vil),
    CONSTRAINT fk_ville_province FOREIGN KEY (num_prov) REFERENCES province (num_prov)
) ENGINE=InnoDB COMMENT='Ville (Num_Vil, Nom_Vil, #Num_Prov) - association "existe"';

CREATE TABLE rue (
    num_rue     INT UNSIGNED      NOT NULL AUTO_INCREMENT,
    nom_rue     VARCHAR(50)       NOT NULL,
    num_vil     SMALLINT UNSIGNED NOT NULL,
    CONSTRAINT pk_rue        PRIMARY KEY (num_rue),
    CONSTRAINT uq_rue_nom    UNIQUE (num_vil, nom_rue),
    CONSTRAINT fk_rue_ville  FOREIGN KEY (num_vil) REFERENCES ville (num_vil)
) ENGINE=InnoDB COMMENT='Rue (Num_Rue, Nom_Rue, #Num_Vil) - association "se trouve"';

-- Company information printed on sale documents (single row)
CREATE TABLE entreprise (
    id_entreprise   TINYINT UNSIGNED  NOT NULL DEFAULT 1,
    nom_entreprise  VARCHAR(50)       NOT NULL,
    annee_creation  SMALLINT UNSIGNED NOT NULL,
    num_rue         INT UNSIGNED      NULL,
    phone_1         VARCHAR(20)       NOT NULL,
    phone_2         VARCHAR(20)       NULL,
    email           VARCHAR(50)       NULL,
    CONSTRAINT pk_entreprise        PRIMARY KEY (id_entreprise),
    CONSTRAINT ck_entreprise_unique CHECK (id_entreprise = 1),
    CONSTRAINT fk_entreprise_rue    FOREIGN KEY (num_rue) REFERENCES rue (num_rue)
) ENGINE=InnoDB COMMENT='Company details (phones shown on invoices)';

-- -----------------------------------------------------------------------------
-- 2. BANKS & CURRENCIES
-- -----------------------------------------------------------------------------
CREATE TABLE argent (
    id_arg      TINYINT UNSIGNED  NOT NULL AUTO_INCREMENT,
    code_arg    CHAR(3)           NOT NULL COMMENT 'ISO 4217 code: USD, LBP, EUR...',
    desc_arg    VARCHAR(100)      NOT NULL,
    CONSTRAINT pk_argent       PRIMARY KEY (id_arg),
    CONSTRAINT uq_argent_code  UNIQUE (code_arg),
    CONSTRAINT ck_argent_code  CHECK (code_arg REGEXP '^[A-Z]{3}$')
) ENGINE=InnoDB COMMENT='Argent (ID_arg, Desc_arg) - currency';

CREATE TABLE banque (
    id_bq       SMALLINT UNSIGNED NOT NULL AUTO_INCREMENT,
    nom_bq      VARCHAR(30)       NOT NULL,
    CONSTRAINT pk_banque     PRIMARY KEY (id_bq),
    CONSTRAINT uq_banque_nom UNIQUE (nom_bq)
) ENGINE=InnoDB COMMENT='Banque (ID_Bq, Nom_Bq)';

CREATE TABLE branche (
    id_brh      INT UNSIGNED      NOT NULL AUTO_INCREMENT,
    nom_brh     VARCHAR(30)       NOT NULL,
    phone_brh   VARCHAR(20)       NULL,
    id_bq       SMALLINT UNSIGNED NOT NULL,
    CONSTRAINT pk_branche        PRIMARY KEY (id_brh),
    CONSTRAINT uq_branche_nom    UNIQUE (id_bq, nom_brh),
    CONSTRAINT fk_branche_banque FOREIGN KEY (id_bq) REFERENCES banque (id_bq),
    CONSTRAINT ck_branche_phone  CHECK (phone_brh IS NULL OR phone_brh REGEXP '^[+]?[0-9]{6,15}$')
) ENGINE=InnoDB COMMENT='Branche (ID_brh, Nom_brh, Phone_brh, #ID_Bq) - association "de"';

CREATE TABLE type_transaction (
    id_type     TINYINT UNSIGNED  NOT NULL AUTO_INCREMENT,
    code_type   VARCHAR(20)       NOT NULL COMMENT 'stable code used by the procedures',
    desc_type   VARCHAR(100)      NOT NULL,
    sens        ENUM('ENTREE','SORTIE') NOT NULL COMMENT 'ENTREE = money in, SORTIE = money out',
    CONSTRAINT pk_type_transaction        PRIMARY KEY (id_type),
    CONSTRAINT uq_type_transaction_code   UNIQUE (code_type),
    CONSTRAINT uq_type_transaction_desc   UNIQUE (desc_type)
) ENGINE=InnoDB COMMENT='Type transaction (ID_type, Desc_type)';

-- -----------------------------------------------------------------------------
-- 3. PEOPLE : Personne + specialisations Client / Fournisseur / Employe
--    The MCD uses an "XT" partition (exclusive + total): a person is exactly
--    one of client, supplier or employee. Exclusivity is enforced by
--    `type_pers` + a composite foreign key (num, type_pers) in each sub-table.
-- -----------------------------------------------------------------------------
CREATE TABLE personne (
    num_pers      INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    prenom_pers   VARCHAR(25)   NOT NULL,
    nom_pers      VARCHAR(25)   NOT NULL,
    phone_pers    VARCHAR(20)   NULL,
    email_pers    VARCHAR(50)   NULL,
    num_rue       INT UNSIGNED  NULL,
    type_pers     ENUM('CLIENT','FOURNISSEUR','EMPLOYE') NOT NULL,
    date_creation DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT pk_personne        PRIMARY KEY (num_pers),
    CONSTRAINT uq_personne_type   UNIQUE (num_pers, type_pers),
    CONSTRAINT uq_personne_email  UNIQUE (email_pers),
    CONSTRAINT fk_personne_rue    FOREIGN KEY (num_rue) REFERENCES rue (num_rue),
    CONSTRAINT ck_personne_phone  CHECK (phone_pers IS NULL OR phone_pers REGEXP '^[+]?[0-9]{6,15}$'),
    CONSTRAINT ck_personne_email  CHECK (email_pers IS NULL OR email_pers REGEXP '^[^@ ]+@[^@ ]+\\.[^@ ]+$')
) ENGINE=InnoDB COMMENT='Personne (Num_Pers, Prenom_Pers, Nom_Pers, Phone_Pers, Email_Pers, #Num_Rue)';

CREATE INDEX ix_personne_nom ON personne (nom_pers, prenom_pers);

CREATE TABLE client (
    num_client  INT UNSIGNED  NOT NULL,
    type_pers   ENUM('CLIENT','FOURNISSEUR','EMPLOYE') NOT NULL DEFAULT 'CLIENT',
    CONSTRAINT pk_client          PRIMARY KEY (num_client),
    CONSTRAINT ck_client_type     CHECK (type_pers = 'CLIENT'),
    CONSTRAINT fk_client_personne FOREIGN KEY (num_client, type_pers)
        REFERENCES personne (num_pers, type_pers)
) ENGINE=InnoDB COMMENT='Client (#Num_Client)';

CREATE TABLE fournisseur (
    num_frs        INT UNSIGNED NOT NULL,
    type_pers      ENUM('CLIENT','FOURNISSEUR','EMPLOYE') NOT NULL DEFAULT 'FOURNISSEUR',
    raison_sociale VARCHAR(60)  NULL COMMENT 'Company name of the supplier',
    CONSTRAINT pk_fournisseur          PRIMARY KEY (num_frs),
    CONSTRAINT ck_fournisseur_type     CHECK (type_pers = 'FOURNISSEUR'),
    CONSTRAINT fk_fournisseur_personne FOREIGN KEY (num_frs, type_pers)
        REFERENCES personne (num_pers, type_pers)
) ENGINE=InnoDB COMMENT='Fournisseur (#Num_Frs)';

CREATE TABLE departement (
    id_dept     SMALLINT UNSIGNED NOT NULL AUTO_INCREMENT,
    nom_dept    VARCHAR(30)       NOT NULL,
    CONSTRAINT pk_departement     PRIMARY KEY (id_dept),
    CONSTRAINT uq_departement_nom UNIQUE (nom_dept)
) ENGINE=InnoDB COMMENT='Dept (ID_dept, Nom_dept)';

CREATE TABLE specialisation (
    num_spec    TINYINT UNSIGNED  NOT NULL AUTO_INCREMENT,
    nom_spec    VARCHAR(30)       NOT NULL,
    CONSTRAINT pk_specialisation     PRIMARY KEY (num_spec),
    CONSTRAINT uq_specialisation_nom UNIQUE (nom_spec)
) ENGINE=InnoDB COMMENT='Specialisation (Num_Spec, Nom_Spec)';

CREATE TABLE employe (
    num_emp          INT UNSIGNED       NOT NULL,
    type_pers        ENUM('CLIENT','FOURNISSEUR','EMPLOYE') NOT NULL DEFAULT 'EMPLOYE',
    prenom_pere_emp  VARCHAR(25)        NOT NULL,
    datenais_emp     DATE               NOT NULL,
    num_spec         TINYINT UNSIGNED   NOT NULL COMMENT 'association "Avoir"',
    id_dept          SMALLINT UNSIGNED  NOT NULL COMMENT 'association "travail"',
    date_embauche    DATE               NOT NULL,
    salaire_base     DECIMAL(15,2)      NOT NULL,
    id_arg_salaire   TINYINT UNSIGNED   NOT NULL COMMENT 'currency of the salary',
    id_brh           INT UNSIGNED       NULL COMMENT 'bank branch of the salary account',
    num_compte       VARCHAR(30)        NULL COMMENT 'salary bank account number',
    actif            BOOLEAN            NOT NULL DEFAULT TRUE,
    CONSTRAINT pk_employe                PRIMARY KEY (num_emp),
    CONSTRAINT ck_employe_type           CHECK (type_pers = 'EMPLOYE'),
    CONSTRAINT ck_employe_embauche       CHECK (date_embauche > datenais_emp),
    CONSTRAINT ck_employe_salaire        CHECK (salaire_base > 0),
    CONSTRAINT ck_employe_compte         CHECK ((id_brh IS NULL) = (num_compte IS NULL)),
    CONSTRAINT uq_employe_compte         UNIQUE (id_brh, num_compte),
    CONSTRAINT fk_employe_personne       FOREIGN KEY (num_emp, type_pers)
        REFERENCES personne (num_pers, type_pers),
    CONSTRAINT fk_employe_specialisation FOREIGN KEY (num_spec)       REFERENCES specialisation (num_spec),
    CONSTRAINT fk_employe_departement    FOREIGN KEY (id_dept)        REFERENCES departement (id_dept),
    CONSTRAINT fk_employe_argent         FOREIGN KEY (id_arg_salaire) REFERENCES argent (id_arg),
    CONSTRAINT fk_employe_branche        FOREIGN KEY (id_brh)         REFERENCES branche (id_brh)
) ENGINE=InnoDB COMMENT='Employe (#Num_Emp, Prenom_Pere_Emp, DateNais_Emp, #Num_Spec, #ID_dept)';

-- -----------------------------------------------------------------------------
-- 4. PRODUCT CATALOGUE
-- -----------------------------------------------------------------------------
CREATE TABLE couleur (
    num_coul    TINYINT UNSIGNED  NOT NULL AUTO_INCREMENT,
    nom_coul    VARCHAR(15)       NOT NULL,
    CONSTRAINT pk_couleur     PRIMARY KEY (num_coul),
    CONSTRAINT uq_couleur_nom UNIQUE (nom_coul)
) ENGINE=InnoDB COMMENT='Couleur (Num_Coul, Nom_Coul)';

CREATE TABLE categorie (
    num_catg    TINYINT UNSIGNED  NOT NULL AUTO_INCREMENT,
    nom_catg    VARCHAR(30)       NOT NULL,
    CONSTRAINT pk_categorie     PRIMARY KEY (num_catg),
    CONSTRAINT uq_categorie_nom UNIQUE (nom_catg)
) ENGINE=InnoDB COMMENT='Categorie (Num_Catg, Nom_Catg)';

CREATE TABLE groupe_age (
    num_grp     TINYINT UNSIGNED  NOT NULL AUTO_INCREMENT,
    nom_grp     VARCHAR(30)       NOT NULL,
    CONSTRAINT pk_groupe_age     PRIMARY KEY (num_grp),
    CONSTRAINT uq_groupe_age_nom UNIQUE (nom_grp)
) ENGINE=InnoDB COMMENT='Grp d age (Num_Grp, Nom_Grp)';

CREATE TABLE modele (
    num_mod     SMALLINT UNSIGNED NOT NULL AUTO_INCREMENT,
    nom_mod     VARCHAR(30)       NOT NULL,
    remq_mod    VARCHAR(100)      NULL,
    CONSTRAINT pk_modele     PRIMARY KEY (num_mod),
    CONSTRAINT uq_modele_nom UNIQUE (nom_mod)
) ENGINE=InnoDB COMMENT='Modele (Num_Mod, Nom_Mod, Remq_Mod)';

CREATE TABLE produit (
    num_prd        SMALLINT UNSIGNED NOT NULL AUTO_INCREMENT,
    nom_prd        VARCHAR(40)       NOT NULL,
    num_mod        SMALLINT UNSIGNED NOT NULL COMMENT 'association "accomplir"',
    num_grp        TINYINT UNSIGNED  NOT NULL COMMENT 'association "appartenir"',
    num_catg       TINYINT UNSIGNED  NOT NULL COMMENT 'association "assigne"',
    num_coul       TINYINT UNSIGNED  NOT NULL COMMENT 'association "a"',
    prix_unitaire  DECIMAL(12,2)     NOT NULL COMMENT 'catalogue sale price in USD',
    actif          BOOLEAN           NOT NULL DEFAULT TRUE,
    CONSTRAINT pk_produit            PRIMARY KEY (num_prd),
    CONSTRAINT uq_produit            UNIQUE (nom_prd, num_mod, num_grp, num_coul),
    CONSTRAINT ck_produit_prix       CHECK (prix_unitaire >= 0),
    CONSTRAINT fk_produit_modele     FOREIGN KEY (num_mod)  REFERENCES modele (num_mod),
    CONSTRAINT fk_produit_groupe_age FOREIGN KEY (num_grp)  REFERENCES groupe_age (num_grp),
    CONSTRAINT fk_produit_categorie  FOREIGN KEY (num_catg) REFERENCES categorie (num_catg),
    CONSTRAINT fk_produit_couleur    FOREIGN KEY (num_coul) REFERENCES couleur (num_coul)
) ENGINE=InnoDB COMMENT='Produit (Num_Prd, Nom_Prd, #Num_Mod, #Num_Grp, #Num_Catg, #Num_Coul)';

-- -----------------------------------------------------------------------------
-- 5. ORDERS & INVOICES
-- -----------------------------------------------------------------------------
CREATE TABLE commande (
    num_cmd     INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    date_cmd    DATE          NOT NULL DEFAULT (CURRENT_DATE),
    num_client  INT UNSIGNED  NOT NULL COMMENT 'association "Livre"',
    num_frs     INT UNSIGNED  NULL     COMMENT 'association "faire" - supplier of the raw materials',
    statut      ENUM('EN_ATTENTE','EN_PRODUCTION','PRETE','LIVREE','ANNULEE')
                              NOT NULL DEFAULT 'EN_ATTENTE',
    remarque    VARCHAR(255)  NULL,
    CONSTRAINT pk_commande             PRIMARY KEY (num_cmd),
    CONSTRAINT fk_commande_client      FOREIGN KEY (num_client) REFERENCES client (num_client),
    CONSTRAINT fk_commande_fournisseur FOREIGN KEY (num_frs)    REFERENCES fournisseur (num_frs)
) ENGINE=InnoDB COMMENT='Commandes (Num_Cmd, Date_Cmd, #Num_Client, #Num_Frs)';

CREATE INDEX ix_commande_date ON commande (date_cmd);

CREATE TABLE commande_produit (
    num_cmd          INT UNSIGNED      NOT NULL,
    num_prd          SMALLINT UNSIGNED NOT NULL,
    qte              SMALLINT UNSIGNED NOT NULL,
    caracteristiques VARCHAR(255)      NULL COMMENT 'size, embroidery, details chosen by the client',
    CONSTRAINT pk_commande_produit          PRIMARY KEY (num_cmd, num_prd),
    CONSTRAINT ck_commande_produit_qte      CHECK (qte > 0),
    CONSTRAINT fk_commande_produit_commande FOREIGN KEY (num_cmd) REFERENCES commande (num_cmd),
    CONSTRAINT fk_commande_produit_produit  FOREIGN KEY (num_prd) REFERENCES produit (num_prd)
) ENGINE=InnoDB COMMENT='Commande produit (Qte, #Num_Prd, #Num_Cmd) - association "commande"';

CREATE TABLE transaction_bancaire (
    num_trans      INT UNSIGNED      NOT NULL AUTO_INCREMENT,
    date_trans     DATE              NOT NULL,
    valeur_trans   DECIMAL(15,2)     NOT NULL,
    id_type        TINYINT UNSIGNED  NOT NULL COMMENT 'association "nature"',
    id_arg         TINYINT UNSIGNED  NOT NULL COMMENT 'association "en"',
    id_brh         INT UNSIGNED      NOT NULL COMMENT 'association "dans"',
    num_emp_benef  INT UNSIGNED      NULL COMMENT 'employee receiving a salary transfer',
    mois_salaire   DATE              NULL COMMENT 'first day of the paid month',
    reference      VARCHAR(50)       NULL,
    CONSTRAINT pk_transaction           PRIMARY KEY (num_trans),
    CONSTRAINT ck_transaction_valeur    CHECK (valeur_trans > 0),
    CONSTRAINT ck_transaction_salaire   CHECK ((num_emp_benef IS NULL) = (mois_salaire IS NULL)),
    CONSTRAINT ck_transaction_mois      CHECK (mois_salaire IS NULL OR DAY(mois_salaire) = 1),
    CONSTRAINT uq_transaction_salaire   UNIQUE (num_emp_benef, mois_salaire),
    CONSTRAINT fk_transaction_type      FOREIGN KEY (id_type)       REFERENCES type_transaction (id_type),
    CONSTRAINT fk_transaction_argent    FOREIGN KEY (id_arg)        REFERENCES argent (id_arg),
    CONSTRAINT fk_transaction_branche   FOREIGN KEY (id_brh)        REFERENCES branche (id_brh),
    CONSTRAINT fk_transaction_employe   FOREIGN KEY (num_emp_benef) REFERENCES employe (num_emp)
) ENGINE=InnoDB COMMENT='Transaction (Num_trans, Date_trans, Valeur_trans, #ID_type, #ID_arg, #ID_brh)';

CREATE INDEX ix_transaction_date ON transaction_bancaire (date_trans);

CREATE TABLE facture (
    num_facture     INT UNSIGNED      NOT NULL AUTO_INCREMENT,
    date_facture    DATE              NOT NULL DEFAULT (CURRENT_DATE),
    num_cmd         INT UNSIGNED      NOT NULL COMMENT 'invoiced order (gives the client)',
    id_arg          TINYINT UNSIGNED  NOT NULL COMMENT 'invoice currency',
    num_emp_vendeur INT UNSIGNED      NULL COMMENT 'sales employee who issued the invoice',
    num_trans       INT UNSIGNED      NULL COMMENT 'association "sous forme" (MLD: Num_trans)',
    nb_copies       TINYINT UNSIGNED  NOT NULL DEFAULT 2 COMMENT 'sale documents: 2 copies (client + company)',
    CONSTRAINT pk_facture             PRIMARY KEY (num_facture),
    CONSTRAINT ck_facture_copies      CHECK (nb_copies = 2),
    CONSTRAINT fk_facture_commande    FOREIGN KEY (num_cmd)         REFERENCES commande (num_cmd),
    CONSTRAINT fk_facture_argent      FOREIGN KEY (id_arg)          REFERENCES argent (id_arg),
    CONSTRAINT fk_facture_employe     FOREIGN KEY (num_emp_vendeur) REFERENCES employe (num_emp),
    CONSTRAINT fk_facture_transaction FOREIGN KEY (num_trans)       REFERENCES transaction_bancaire (num_trans)
) ENGINE=InnoDB COMMENT='Facture (Num_Facture, Date_Facture, #Num_Cmd, #Num_trans)';

CREATE INDEX ix_facture_date ON facture (date_facture);

CREATE TABLE facture_ligne (
    num_facture    INT UNSIGNED      NOT NULL,
    num_prd        SMALLINT UNSIGNED NOT NULL,
    qte            SMALLINT UNSIGNED NOT NULL,
    prix_unitaire  DECIMAL(15,2)     NOT NULL COMMENT 'in the invoice currency',
    CONSTRAINT pk_facture_ligne         PRIMARY KEY (num_facture, num_prd),
    CONSTRAINT ck_facture_ligne_qte     CHECK (qte > 0),
    CONSTRAINT ck_facture_ligne_prix    CHECK (prix_unitaire >= 0),
    CONSTRAINT fk_facture_ligne_facture FOREIGN KEY (num_facture) REFERENCES facture (num_facture),
    CONSTRAINT fk_facture_ligne_produit FOREIGN KEY (num_prd)     REFERENCES produit (num_prd)
) ENGINE=InnoDB COMMENT='Invoice lines - association "execut" (Produit / Facture)';

-- -----------------------------------------------------------------------------
-- 6. PAYMENTS
--    A payment is EITHER a client payment on an invoice (num_facture)
--    OR a payment delivered to a supplier (num_frs, "document de reçu").
--    Clients may pay in several instalments, by cash / cheque..., in USD / LBP.
-- -----------------------------------------------------------------------------
CREATE TABLE paiement (
    num_paie      INT UNSIGNED      NOT NULL AUTO_INCREMENT COMMENT 'Séquence',
    montant_paie  DECIMAL(15,2)     NOT NULL COMMENT 'amount in the payment currency',
    date_paie     DATE              NOT NULL DEFAULT (CURRENT_DATE),
    desc_paie     VARCHAR(100)      NULL,
    mode_paie     ENUM('ESPECES','CHEQUE','VIREMENT','CARTE') NOT NULL DEFAULT 'ESPECES',
    id_arg        TINYINT UNSIGNED  NOT NULL COMMENT 'payment currency',
    taux_change   DECIMAL(22,12)     NOT NULL DEFAULT 1
                  COMMENT 'invoice-currency units per 1 payment-currency unit (1 when same currency)',
    num_facture   INT UNSIGNED      NULL COMMENT 'association "Asso 27" (client payment)',
    num_frs       INT UNSIGNED      NULL COMMENT 'supplier payment ("document de reçu")',
    num_emp       INT UNSIGNED      NOT NULL COMMENT 'association "pour" - employee who handled it',
    num_trans     INT UNSIGNED      NULL COMMENT 'association "ramasser" - bank transaction',
    CONSTRAINT pk_paiement             PRIMARY KEY (num_paie),
    CONSTRAINT ck_paiement_montant     CHECK (montant_paie > 0),
    CONSTRAINT ck_paiement_taux        CHECK (taux_change > 0),
    CONSTRAINT ck_paiement_cible       CHECK ((num_facture IS NULL) <> (num_frs IS NULL)),
    CONSTRAINT fk_paiement_argent      FOREIGN KEY (id_arg)      REFERENCES argent (id_arg),
    CONSTRAINT fk_paiement_facture     FOREIGN KEY (num_facture) REFERENCES facture (num_facture),
    CONSTRAINT fk_paiement_fournisseur FOREIGN KEY (num_frs)     REFERENCES fournisseur (num_frs),
    CONSTRAINT fk_paiement_employe     FOREIGN KEY (num_emp)     REFERENCES employe (num_emp),
    CONSTRAINT fk_paiement_transaction FOREIGN KEY (num_trans)   REFERENCES transaction_bancaire (num_trans)
) ENGINE=InnoDB COMMENT='Paiement (Num_Paie, Montant_Paie, Date_Paie, Desc_Paie, #Num_trans, #Num_Frs, #Num_Emp)';

CREATE INDEX ix_paiement_date ON paiement (date_paie);

-- -----------------------------------------------------------------------------
-- 7. RAW MATERIALS, SUPPLIER DELIVERIES & PRODUCTION
-- -----------------------------------------------------------------------------
CREATE TABLE unite_mesure (
    num_unitm   TINYINT UNSIGNED  NOT NULL AUTO_INCREMENT,
    desc_unitm  VARCHAR(70)       NOT NULL,
    symbole     VARCHAR(10)       NOT NULL,
    CONSTRAINT pk_unite_mesure         PRIMARY KEY (num_unitm),
    CONSTRAINT uq_unite_mesure_symbole UNIQUE (symbole)
) ENGINE=InnoDB COMMENT='Unite mesure (Num_UnitM, Desc_UnitM)';

CREATE TABLE marque (
    num_marq    SMALLINT UNSIGNED NOT NULL AUTO_INCREMENT,
    nom_marq    VARCHAR(30)       NOT NULL,
    CONSTRAINT pk_marque     PRIMARY KEY (num_marq),
    CONSTRAINT uq_marque_nom UNIQUE (nom_marq)
) ENGINE=InnoDB COMMENT='Marque (Num_Marq, Nom_Marq)';

CREATE TABLE matiere_premiere (
    num_mat       SMALLINT UNSIGNED NOT NULL AUTO_INCREMENT,
    nom_mat       VARCHAR(30)       NOT NULL,
    desc_mat      VARCHAR(100)      NULL,
    num_marq      SMALLINT UNSIGNED NOT NULL COMMENT 'association "construit"',
    num_unitm     TINYINT UNSIGNED  NOT NULL COMMENT 'association "mesure"',
    seuil_alerte  DECIMAL(12,3)     NOT NULL DEFAULT 0 COMMENT 'minimum stock before re-ordering',
    CONSTRAINT pk_matiere_premiere        PRIMARY KEY (num_mat),
    CONSTRAINT uq_matiere_premiere        UNIQUE (nom_mat, num_marq),
    CONSTRAINT ck_matiere_premiere_seuil  CHECK (seuil_alerte >= 0),
    CONSTRAINT fk_matiere_premiere_marque FOREIGN KEY (num_marq)  REFERENCES marque (num_marq),
    CONSTRAINT fk_matiere_premiere_unite  FOREIGN KEY (num_unitm) REFERENCES unite_mesure (num_unitm)
) ENGINE=InnoDB COMMENT='Mat-1er (Num_Mat_1er, Nom_Mat_1er, Desc_Mat_1er, #Num_Marq, #Num_UnitM)';

CREATE TABLE bon_livraison (
    num_bl      INT UNSIGNED      NOT NULL AUTO_INCREMENT,
    date_bl     DATE              NOT NULL DEFAULT (CURRENT_DATE),
    num_frs     INT UNSIGNED      NOT NULL,
    num_cmd     INT UNSIGNED      NULL COMMENT 'client order this purchase is for (optional)',
    id_arg      TINYINT UNSIGNED  NOT NULL,
    num_emp     INT UNSIGNED      NULL COMMENT 'purchasing employee who received the goods',
    CONSTRAINT pk_bon_livraison             PRIMARY KEY (num_bl),
    CONSTRAINT fk_bon_livraison_fournisseur FOREIGN KEY (num_frs) REFERENCES fournisseur (num_frs),
    CONSTRAINT fk_bon_livraison_commande    FOREIGN KEY (num_cmd) REFERENCES commande (num_cmd),
    CONSTRAINT fk_bon_livraison_argent      FOREIGN KEY (id_arg)  REFERENCES argent (id_arg),
    CONSTRAINT fk_bon_livraison_employe     FOREIGN KEY (num_emp) REFERENCES employe (num_emp)
) ENGINE=InnoDB COMMENT='Bon de livraison - delivery note filled by the supplier (business rules)';

CREATE TABLE bon_livraison_ligne (
    num_bl         INT UNSIGNED      NOT NULL,
    num_mat        SMALLINT UNSIGNED NOT NULL,
    qte            DECIMAL(12,3)     NOT NULL,
    prix_unitaire  DECIMAL(15,2)     NOT NULL,
    CONSTRAINT pk_bon_livraison_ligne         PRIMARY KEY (num_bl, num_mat),
    CONSTRAINT ck_bon_livraison_ligne_qte     CHECK (qte > 0),
    CONSTRAINT ck_bon_livraison_ligne_prix    CHECK (prix_unitaire >= 0),
    CONSTRAINT fk_bon_livraison_ligne_bl      FOREIGN KEY (num_bl)  REFERENCES bon_livraison (num_bl),
    CONSTRAINT fk_bon_livraison_ligne_matiere FOREIGN KEY (num_mat) REFERENCES matiere_premiere (num_mat)
) ENGINE=InnoDB COMMENT='Delivery note lines (description, price, quantity, unit)';

CREATE TABLE production (
    num_prod      INT UNSIGNED      NOT NULL AUTO_INCREMENT,
    date_prod     DATE              NOT NULL DEFAULT (CURRENT_DATE),
    num_prd       SMALLINT UNSIGNED NOT NULL COMMENT 'product being manufactured',
    num_cmd       INT UNSIGNED      NULL     COMMENT 'client order being fulfilled',
    qte_produite  SMALLINT UNSIGNED NOT NULL,
    CONSTRAINT pk_production          PRIMARY KEY (num_prod),
    CONSTRAINT ck_production_qte      CHECK (qte_produite > 0),
    CONSTRAINT fk_production_produit  FOREIGN KEY (num_prd) REFERENCES produit (num_prd),
    CONSTRAINT fk_production_commande FOREIGN KEY (num_cmd) REFERENCES commande (num_cmd)
) ENGINE=InnoDB COMMENT='Production (Num_Prod, Date_Prod)';

CREATE INDEX ix_production_date ON production (date_prod);

CREATE TABLE production_matiere (
    num_prod    INT UNSIGNED      NOT NULL,
    num_mat     SMALLINT UNSIGNED NOT NULL,
    qte         DECIMAL(12,3)     NOT NULL,
    CONSTRAINT pk_production_matiere            PRIMARY KEY (num_prod, num_mat),
    CONSTRAINT ck_production_matiere_qte        CHECK (qte > 0),
    CONSTRAINT fk_production_matiere_production FOREIGN KEY (num_prod) REFERENCES production (num_prod),
    CONSTRAINT fk_production_matiere_matiere    FOREIGN KEY (num_mat)  REFERENCES matiere_premiere (num_mat)
) ENGINE=InnoDB COMMENT='Production Mat-1er (Qte, #Num_Prod, #Num_Mat_1er) - association "utilise"';

CREATE TABLE employe_production (
    num_emp     INT UNSIGNED      NOT NULL,
    num_prod    INT UNSIGNED      NOT NULL,
    qte         SMALLINT UNSIGNED NOT NULL COMMENT 'pieces made by this employee',
    CONSTRAINT pk_employe_production            PRIMARY KEY (num_emp, num_prod),
    CONSTRAINT ck_employe_production_qte        CHECK (qte > 0),
    CONSTRAINT fk_employe_production_employe    FOREIGN KEY (num_emp)  REFERENCES employe (num_emp),
    CONSTRAINT fk_employe_production_production FOREIGN KEY (num_prod) REFERENCES production (num_prod)
) ENGINE=InnoDB COMMENT='Employe production (Qte, #Num_Emp, #Num_Prod) - association "produire"';

-- -----------------------------------------------------------------------------
-- 8. AUDIT LOG (filled by triggers on money-related tables)
-- -----------------------------------------------------------------------------
CREATE TABLE journal_audit (
    id_audit     BIGINT UNSIGNED   NOT NULL AUTO_INCREMENT,
    nom_table    VARCHAR(64)       NOT NULL,
    operation    ENUM('INSERT','UPDATE','DELETE') NOT NULL,
    cle          VARCHAR(100)      NOT NULL COMMENT 'primary key value of the changed row',
    anciennes    JSON              NULL,
    nouvelles    JSON              NULL,
    utilisateur  VARCHAR(400)      NOT NULL DEFAULT (USER()),
    date_action  DATETIME(3)       NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    CONSTRAINT pk_journal_audit PRIMARY KEY (id_audit)
) ENGINE=InnoDB COMMENT='Audit trail of payments, invoices and bank transactions';

CREATE INDEX ix_journal_audit_table ON journal_audit (nom_table, cle);

-- -----------------------------------------------------------------------------
-- 9. APPLICATION USERS (web interface login - managed by the company admin)
-- -----------------------------------------------------------------------------
CREATE TABLE utilisateur (
    id_utilisateur     INT UNSIGNED      NOT NULL AUTO_INCREMENT,
    login              VARCHAR(50)       NOT NULL,
    nom_affiche        VARCHAR(80)       NOT NULL,
    email              VARCHAR(100)      NULL,
    role               ENUM('ADMIN','DIRECTION','VENTE','COMPTABLE','ACHAT','PRODUCTION') NOT NULL,
    mot_de_passe_hash  VARCHAR(255)      NOT NULL COMMENT 'scrypt hash - never the password itself',
    num_emp            INT UNSIGNED      NULL COMMENT 'optional link to the employee record',
    actif              BOOLEAN           NOT NULL DEFAULT TRUE,
    doit_changer_mdp   BOOLEAN           NOT NULL DEFAULT TRUE COMMENT 'force a new password at next login',
    echecs_connexion   TINYINT UNSIGNED  NOT NULL DEFAULT 0,
    bloque_jusqua      DATETIME          NULL COMMENT 'temporary lock after too many failures',
    version_session    INT UNSIGNED      NOT NULL DEFAULT 1 COMMENT 'incremented to log out every session',
    derniere_connexion DATETIME          NULL,
    date_creation      DATETIME          NOT NULL DEFAULT CURRENT_TIMESTAMP,
    cree_par           VARCHAR(50)       NULL,
    CONSTRAINT pk_utilisateur          PRIMARY KEY (id_utilisateur),
    CONSTRAINT uq_utilisateur_login    UNIQUE (login),
    CONSTRAINT uq_utilisateur_employe  UNIQUE (num_emp),
    CONSTRAINT ck_utilisateur_login    CHECK (login REGEXP '^[a-z0-9._-]{3,50}$'),
    CONSTRAINT ck_utilisateur_email    CHECK (email IS NULL OR email REGEXP '^[^@ ]+@[^@ ]+\\.[^@ ]+$'),
    CONSTRAINT fk_utilisateur_employe  FOREIGN KEY (num_emp) REFERENCES employe (num_emp)
) ENGINE=InnoDB COMMENT='Web interface accounts (one per employee)';

CREATE TABLE journal_connexion (
    id_evenement    BIGINT UNSIGNED   NOT NULL AUTO_INCREMENT,
    login           VARCHAR(50)       NOT NULL,
    id_utilisateur  INT UNSIGNED      NULL,
    evenement       ENUM('SUCCES','ECHEC','BLOQUE','DECONNEXION','MDP_CHANGE',
                         'COMPTE_CREE','COMPTE_MODIFIE','MDP_REINITIALISE') NOT NULL,
    adresse_ip      VARCHAR(45)       NULL,
    details         VARCHAR(255)      NULL,
    date_evenement  DATETIME(3)       NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    CONSTRAINT pk_journal_connexion PRIMARY KEY (id_evenement)
) ENGINE=InnoDB COMMENT='Security log: logins, failures, account changes';

CREATE INDEX ix_journal_connexion_date  ON journal_connexion (date_evenement);
CREATE INDEX ix_journal_connexion_login ON journal_connexion (login);

-- -----------------------------------------------------------------------------
-- 10. VERSIONING (installed version and applied migrations)
-- -----------------------------------------------------------------------------
CREATE TABLE version_schema (
    id_version        INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    version           VARCHAR(20)   NOT NULL,
    type_operation    ENUM('INSTALL','UPGRADE') NOT NULL,
    date_installation DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT pk_version_schema PRIMARY KEY (id_version)
) ENGINE=InnoDB COMMENT='History of installed versions (last row = current version)';

CREATE TABLE migration_appliquee (
    nom_fichier       VARCHAR(100)  NOT NULL,
    date_application  DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT pk_migration_appliquee PRIMARY KEY (nom_fichier)
) ENGINE=InnoDB COMMENT='sql/migrations files already applied by scripts/upgrade.sh';

SET FOREIGN_KEY_CHECKS = 1;
