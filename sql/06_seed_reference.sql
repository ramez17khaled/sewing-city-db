-- =============================================================================
--  SEWING CITY - 06_seed_reference.sql
--  Reference / lookup data needed by the application (production ready).
--  Every list can be edited from Administration > Reference lists.
--  Bank names, streets, phone numbers are FICTITIOUS.
-- =============================================================================

USE sewing_city;
SET NAMES utf8mb4 COLLATE utf8mb4_0900_ai_ci;

START TRANSACTION;

-- -----------------------------------------------------------------------------
-- Geography (Lebanon - the 8 governorates)
-- -----------------------------------------------------------------------------
INSERT INTO pays (num_pays, nom_pays) VALUES
    (1, 'Lebanon'), (2, 'Syria'), (3, 'Turkey'), (4, 'China');

INSERT INTO province (num_prov, nom_prov, num_pays) VALUES
    (1, 'Akkar', 1), (2, 'North Lebanon', 1), (3, 'Beirut', 1), (4, 'Mount Lebanon', 1),
    (5, 'Beqaa', 1), (6, 'Baalbek-Hermel', 1), (7, 'South Lebanon', 1), (8, 'Nabatieh', 1),
    (9, 'Istanbul', 3), (10, 'Guangdong', 4);

INSERT INTO ville (num_vil, nom_vil, num_prov) VALUES
    (1, 'Halba', 1), (2, 'Qoubaiyat', 1), (3, 'Bebnine', 1), (4, 'Bireh', 1), (5, 'Machha', 1),
    (6, 'Tripoli', 2), (7, 'Zgharta', 2), (8, 'Minieh', 2),
    (9, 'Beirut', 3),
    (10, 'Jounieh', 4), (11, 'Byblos', 4),
    (12, 'Zahle', 5), (13, 'Sidon', 7),
    (14, 'Istanbul', 9), (15, 'Guangzhou', 10);

INSERT INTO rue (num_rue, nom_rue, num_vil) VALUES
    (1,  'Main Street',             1),
    (2,  'Serail Street',           1),
    (3,  'Market Street',           1),
    (4,  'Qoubaiyat Road',          2),
    (5,  'Church Street',           2),
    (6,  'Central Street',          3),
    (7,  'Square Street',           4),
    (8,  'Main Street',             5),
    (9,  'Azmi Street',             6),
    (10, 'Port Street',             6),
    (11, 'Main Street',             7),
    (12, 'Sea Street',              8),
    (13, 'Hamra Street',            9),
    (14, 'Gouraud Street',          9),
    (15, 'Seaside Road',            10),
    (16, 'Old Souk Street',         11),
    (17, 'Brazil Boulevard',        12),
    (18, 'Riad El Solh Street',     13),
    (19, 'Laleli Caddesi',          14),
    (20, 'Textile Market Road',     15);

-- -----------------------------------------------------------------------------
-- Money
-- -----------------------------------------------------------------------------
INSERT INTO argent (id_arg, code_arg, desc_arg) VALUES
    (1, 'USD', 'US dollar ($)'),
    (2, 'LBP', 'Lebanese pound (LBP)'),
    (3, 'EUR', 'Euro (€)');

INSERT INTO type_transaction (id_type, code_type, desc_type, sens) VALUES
    (1, 'DEPOT_CLIENT',  'Customer payments deposit',  'ENTREE'),
    (2, 'SALAIRE',       'Salary transfer',            'SORTIE'),
    (3, 'PAIEMENT_FRS',  'Supplier payment',           'SORTIE'),
    (4, 'VIREMENT_RECU', 'Transfer from a customer',   'ENTREE'),
    (5, 'FRAIS',         'Bank fees',                  'SORTIE'),
    (6, 'SOLDE_INITIAL', 'Account opening balance',    'ENTREE');

INSERT INTO banque (id_bq, nom_bq) VALUES
    (1, 'North Bank'),
    (2, 'Cedar Credit Bank'),
    (3, 'Akkar People''s Bank');

INSERT INTO branche (id_brh, nom_brh, phone_brh, id_bq) VALUES
    (1, 'Halba Center',   '06690001', 1),
    (2, 'Tripoli Azmi',   '06430002', 1),
    (3, 'Halba Serail',   '06690003', 2),
    (4, 'Beirut Hamra',   '01340004', 2),
    (5, 'Qoubaiyat',      '06350005', 3);

-- -----------------------------------------------------------------------------
-- Organisation
-- (Administration, Purchasing, Sales, Production and Accounting are used by
--  the business rules: they cannot be renamed or deleted.)
-- -----------------------------------------------------------------------------
INSERT INTO departement (id_dept, nom_dept) VALUES
    (1, 'Administration'), (2, 'Purchasing'), (3, 'Sales'), (4, 'Production'), (5, 'Accounting');

INSERT INTO specialisation (num_spec, nom_spec) VALUES
    (1, 'Manager'), (2, 'Tailor'), (3, 'Seamstress'), (4, 'Embroiderer'), (5, 'Cutter'),
    (6, 'Presser'), (7, 'Salesperson'), (8, 'Buyer'), (9, 'Accountant'), (10, 'Designer');

-- -----------------------------------------------------------------------------
-- Catalogue lookups
-- -----------------------------------------------------------------------------
INSERT INTO couleur (num_coul, nom_coul) VALUES
    (1, 'White'), (2, 'Black'), (3, 'Red'), (4, 'Blue'), (5, 'Green'),
    (6, 'Beige'), (7, 'Gold'), (8, 'Silver'), (9, 'Burgundy'), (10, 'Pink'), (11, 'Grey');

INSERT INTO categorie (num_catg, nom_catg) VALUES
    (1, 'Clothing'), (2, 'Curtains'), (3, 'Upholstery'), (4, 'Embroidery'),
    (5, 'Household linen'), (6, 'Accessories');

INSERT INTO groupe_age (num_grp, nom_grp) VALUES
    (1, 'Baby (0-2 years)'), (2, 'Child (3-12 years)'), (3, 'Teenager (13-17 years)'),
    (4, 'Adult'), (5, 'Senior'), (6, 'All ages');

INSERT INTO modele (num_mod, nom_mod, remq_mod) VALUES
    (1,  'Embroidered abaya',    'Hand embroidery in gold thread on the sleeves'),
    (2,  'Evening dress',        'Satin with bead embroidery'),
    (3,  'Wedding dress',        'Lace and tulle, made-to-measure train'),
    (4,  'Classic shirt',        'Straight cut, Italian collar'),
    (5,  'School uniform',       'Embroidered school logo'),
    (6,  'Blackout curtain',     'Blackout lining, weighted hem'),
    (7,  'Embroidered sheer',    'Light voile with floral pattern'),
    (8,  'Sofa cover',           'Velvet, made to measure'),
    (9,  'Embroidered tablecloth', 'Cross-stitch embroidery'),
    (10, 'Decorative cushion',   'Removable cover with zip'),
    (11, 'Baby sleeping bag',    'Soft cotton, embroidered name');

-- -----------------------------------------------------------------------------
-- Raw materials lookups
-- -----------------------------------------------------------------------------
INSERT INTO unite_mesure (num_unitm, desc_unitm, symbole) VALUES
    (1, 'Metre',      'm'),
    (2, 'Piece',      'pc'),
    (3, 'Spool',      'spl'),
    (4, 'Kilogram',   'kg'),
    (5, 'Roll',       'rl'),
    (6, 'Box',        'box');

INSERT INTO marque (num_marq, nom_marq) VALUES
    (1, 'Cedar Textile'), (2, 'Golden Thread'), (3, 'Akkar Fabrics'), (4, 'SewPro'), (5, 'Orient Lace');

INSERT INTO matiere_premiere (num_mat, nom_mat, desc_mat, num_marq, num_unitm, seuil_alerte) VALUES
    (1,  'Cotton fabric',      '100% cotton, 1.50 m wide',             3, 1, 50),
    (2,  'Satin fabric',       'Duchess satin, 1.40 m wide',           1, 1, 30),
    (3,  'Velvet',             'Upholstery velvet, 1.40 m wide',       1, 1, 20),
    (4,  'Blackout fabric',    '3-layer blackout, 2.80 m wide',        3, 1, 40),
    (5,  'Voile',              'Polyester voile, 3.00 m wide',         3, 1, 40),
    (6,  'Polyester thread',   '5000 m spool',                         4, 3, 20),
    (7,  'Gold embroidery thread', 'Metallic thread for embroidery machines', 2, 3, 10),
    (8,  'Lace',               'Calais lace',                          5, 1, 15),
    (9,  'Tulle',              'Soft tulle, 3.00 m wide',              5, 1, 15),
    (10, 'Zip',                'Invisible zip, 50 cm',                 4, 2, 50),
    (11, 'Buttons',            'Box of 100 pearl buttons',             4, 6, 5),
    (12, 'Machine needles',    'Box of 10 needles 90/14',              4, 6, 5);

-- -----------------------------------------------------------------------------
-- Installed version (kept equal to version.txt by scripts/version.py)
-- -----------------------------------------------------------------------------
INSERT INTO version_schema (version, type_operation) VALUES ('1.0.0', 'INSTALL');

COMMIT;
