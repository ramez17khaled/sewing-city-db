-- =============================================================================
--  SEWING CITY - 07_sample_data.sql
--  Demo data that walks through the whole business process (Jan - Mar 2026).
--  ALL PEOPLE, PHONES, E-MAILS AND ACCOUNTS ARE FICTITIOUS.
--  Skip this file for a production install (keep 00 -> 06 and 08).
--
--  Data is inserted through the stored procedures, so it is validated by the
--  same rules as the real application.
-- =============================================================================

USE sewing_city;
SET NAMES utf8mb4 COLLATE utf8mb4_0900_ai_ci;

SET @taux_lbp = 89500;              -- LBP for 1 USD
SET @usd_par_lbp = 1 / 89500;       -- USD for 1 LBP

-- -----------------------------------------------------------------------------
-- Company
-- -----------------------------------------------------------------------------
INSERT INTO entreprise (id_entreprise, nom_entreprise, annee_creation, num_rue, phone_1, phone_2, email)
VALUES (1, 'Sewing City', 2006, 1, '06690100', '70000100', 'contact@sewingcity.example');

-- -----------------------------------------------------------------------------
-- Employees  (spec: 1 Manager 2 Tailor 3 Seamstress 4 Embroiderer 5 Cutter
--                   6 Presser 7 Salesperson 8 Buyer 9 Accountant)
--            (dept: 1 Administration 2 Purchasing 3 Sales 4 Production 5 Accounting)
-- -----------------------------------------------------------------------------
CALL sp_ajouter_employe('Karim',   'Haddad',  '70111001', 'karim.haddad@sewingcity.example',   2, 'Youssef', '1978-03-12', 1, 1, '2006-05-01', 1500.00, 'USD', 1, 'NB-100001', @e_gerant);
CALL sp_ajouter_employe('Nadim',   'Saleh',   '70111002', 'nadim.saleh@sewingcity.example',    3, 'Ahmad',   '1988-07-21', 8, 2, '2012-02-15',  700.00, 'USD', 1, 'NB-100002', @e_acheteur);
CALL sp_ajouter_employe('Rania',   'Khoury',  '70111003', 'rania.khoury@sewingcity.example',   1, 'Elias',   '1992-11-02', 7, 3, '2015-09-01',  600.00, 'USD', 3, 'CC-200003', @e_vendeur1);
CALL sp_ajouter_employe('Omar',    'Fakhry',  '70111004', 'omar.fakhry@sewingcity.example',    6, 'Khaled',  '1996-01-30', 7, 3, '2019-03-10',  550.00, 'USD', 3, 'CC-200004', @e_vendeur2);
CALL sp_ajouter_employe('Samir',   'Abdallah','70111005', NULL,                                 7, 'Hassan',  '1975-05-17', 2, 4, '2006-06-01',  650.00, 'USD', 1, 'NB-100005', @e_tailleur1);
CALL sp_ajouter_employe('Walid',   'Merhi',   '70111006', NULL,                                 4, 'Mahmoud', '1985-09-09', 2, 4, '2010-01-04',  600.00, 'USD', 5, 'AP-300006', @e_tailleur2);
CALL sp_ajouter_employe('Maya',    'Daher',   '70111007', 'maya.daher@sewingcity.example',     8, 'Georges', '1990-04-25', 4, 4, '2014-10-01',  620.00, 'USD', 5, 'AP-300007', @e_brodeuse);
CALL sp_ajouter_employe('Layal',   'Hamoud',  '70111008', NULL,                                 1, 'Ali',     '1998-12-14', 3, 4, '2020-07-01',  580.00, 'USD', 1, 'NB-100008', @e_couturiere);
CALL sp_ajouter_employe('Fadi',    'Rifai',   '70111009', NULL,                                 5, 'Mustafa', '1994-08-08', 5, 4, '2018-04-16',  500.00, 'USD', 3, 'CC-200009', @e_coupeur);
CALL sp_ajouter_employe('Hiba',    'Zein',    '70111010', 'hiba.zein@sewingcity.example',      2, 'Samer',   '1987-02-03', 9, 5, '2011-11-01',  800.00, 'USD', 1, 'NB-100010', @e_comptable);
CALL sp_ajouter_employe('Jad',     'Moussa',  '70111011', NULL,                                 3, 'Antoine', '2003-06-19', 6, 4, '2022-09-01', 40000000.00, 'LBP', 3, 'CC-200011', @e_repasseur);
-- Apprentice paid in cash: no bank account, so no salary transfer
CALL sp_ajouter_employe('Ziad',    'Taleb',   '70111012', NULL,                                 8, 'Bilal',   '2007-10-05', 5, 4, '2025-10-01', 250.00, 'USD', NULL, NULL, @e_apprenti);

-- -----------------------------------------------------------------------------
-- Suppliers
-- -----------------------------------------------------------------------------
CALL sp_ajouter_fournisseur('Bassam', 'Kassem',  '06691234', 'sales@akkarfabrics.example',  3,  'Akkar Fabrics SARL',  @f_akkar);
CALL sp_ajouter_fournisseur('Tarek',  'Najjar',  '06441234', 'info@goldenthread.example',   9,  'Golden Thread Trading', @f_fildor);
CALL sp_ajouter_fournisseur('Emre',   'Yilmaz',  '902125550101', 'sales@orientlace.example', 19, 'Orient Lace Ltd',     @f_orient);
CALL sp_ajouter_fournisseur('Wei',    'Chen',    '862088880101', 'export@sewpro.example',   20, 'SewPro Supplies',     @f_sewpro);

-- -----------------------------------------------------------------------------
-- Clients (mostly Akkar and the neighbouring cities)
-- -----------------------------------------------------------------------------
CALL sp_ajouter_client('Fatima',  'Ali',      '71200001', 'fatima.ali@mail.example',     1,  @c1);
CALL sp_ajouter_client('Mona',    'Hassan',   '71200002', NULL,                          4,  @c2);
CALL sp_ajouter_client('Georges', 'Nassar',   '71200003', 'g.nassar@mail.example',       5,  @c3);
CALL sp_ajouter_client('Sara',    'Ibrahim',  '71200004', 'sara.ibrahim@mail.example',   6,  @c4);
CALL sp_ajouter_client('Ahmad',   'Kanaan',   '71200005', NULL,                          9,  @c5);
CALL sp_ajouter_client('Nour',    'Chahine',  '71200006', 'nour.chahine@mail.example',   11, @c6);
CALL sp_ajouter_client('Rami',    'Yassine',  '71200007', NULL,                          7,  @c7);
CALL sp_ajouter_client('Lina',    'Matar',    '71200008', 'lina.matar@mail.example',     13, @c8);
CALL sp_ajouter_client('Al Shams', 'Hotel',   '06690999', 'purchasing@alshams.example',  3,  @c9);
CALL sp_ajouter_client('Al Amal', 'School',   '06690888', 'office@alamal.example',       8,  @c10);

-- -----------------------------------------------------------------------------
-- Products  (model, age group, category, colour, price USD)
-- -----------------------------------------------------------------------------
INSERT INTO produit (num_prd, nom_prd, num_mod, num_grp, num_catg, num_coul, prix_unitaire) VALUES
    (1,  'Black embroidered abaya',     1,  4, 1, 2,  120.00),
    (2,  'Burgundy embroidered abaya',  1,  4, 1, 9,  125.00),
    (3,  'Satin evening dress',         2,  4, 1, 4,  180.00),
    (4,  'Wedding dress',               3,  4, 1, 1,  950.00),
    (5,  'White men''s shirt',          4,  4, 1, 1,   35.00),
    (6,  'Children''s school uniform',  5,  2, 1, 4,   28.00),
    (7,  'Teen school uniform',         5,  3, 1, 4,   32.00),
    (8,  'Blackout curtain (per m)',    6,  6, 2, 11,  22.00),
    (9,  'Embroidered sheer (per m)',   7,  6, 2, 1,   18.00),
    (10, 'Sofa cover, 3 seats',         8,  6, 3, 6,  160.00),
    (11, 'Embroidered tablecloth, 8 seats',  9,  6, 5, 1,   65.00),
    (12, 'Gold decorative cushion',     10, 6, 6, 7,   15.00),
    (13, 'Embroidered baby sleeping bag',  11, 1, 1, 10,  30.00),
    (14, 'Red evening dress',           2,  4, 1, 3,  175.00),
    (15, 'Sofa cover (old model)',      8,  6, 3, 2,  140.00);

UPDATE produit SET actif = FALSE WHERE num_prd = 15;

-- -----------------------------------------------------------------------------
-- Supplier delivery notes - raw materials enter the stock
-- -----------------------------------------------------------------------------
INSERT INTO bon_livraison (num_bl, date_bl, num_frs, num_cmd, id_arg, num_emp) VALUES
    (1, '2026-01-05', @f_akkar,  NULL, fn_id_argent('USD'), @e_acheteur),
    (2, '2026-01-08', @f_fildor, NULL, fn_id_argent('USD'), @e_acheteur),
    (3, '2026-01-15', @f_orient, NULL, fn_id_argent('USD'), @e_acheteur),
    (4, '2026-01-20', @f_sewpro, NULL, fn_id_argent('USD'), @e_acheteur),
    (5, '2026-02-10', @f_akkar,  NULL, fn_id_argent('LBP'), @e_acheteur);

INSERT INTO bon_livraison_ligne (num_bl, num_mat, qte, prix_unitaire) VALUES
    (1, 1, 200, 4.00), (1, 2, 100, 7.00), (1, 3, 80, 9.00), (1, 4, 150, 6.00), (1, 5, 150, 3.00),
    (2, 6, 50, 3.50),  (2, 7, 30, 12.00),
    (3, 8, 60, 15.00), (3, 9, 80, 5.00),
    (4, 10, 200, 0.40), (4, 11, 20, 5.00), (4, 12, 20, 4.00),
    (5, 1, 100, 358000.00);

-- -----------------------------------------------------------------------------
-- Orders, production, invoices and payments
-- -----------------------------------------------------------------------------

-- Order 1: Fatima - 2 abayas -> produced, invoiced in USD, paid at once (cash)
CALL sp_creer_commande(@c1, '2026-01-10', 'Gold embroidery on the sleeves', @cmd1);
CALL sp_ajouter_produit_commande(@cmd1, 1, 1, 'Size M');
CALL sp_ajouter_produit_commande(@cmd1, 2, 1, 'Size L');
UPDATE commande SET num_frs = @f_fildor WHERE num_cmd = @cmd1;
CALL sp_enregistrer_production(1, @cmd1, 1, '2026-01-14',
     JSON_ARRAY(JSON_OBJECT('num_mat', 2, 'qte', 3.5), JSON_OBJECT('num_mat', 7, 'qte', 1), JSON_OBJECT('num_mat', 6, 'qte', 0.5)),
     JSON_ARRAY(JSON_OBJECT('num_emp', @e_tailleur1, 'qte', 1)), @p1);
CALL sp_enregistrer_production(2, @cmd1, 1, '2026-01-15',
     JSON_ARRAY(JSON_OBJECT('num_mat', 2, 'qte', 3.5), JSON_OBJECT('num_mat', 7, 'qte', 1)),
     JSON_ARRAY(JSON_OBJECT('num_emp', @e_brodeuse, 'qte', 1)), @p2);
CALL sp_facturer_commande(@cmd1, 'USD', 1, @e_vendeur1, '2026-01-18', @fac1);
CALL sp_enregistrer_paiement(@fac1, 245.00, 'USD', NULL, 'ESPECES', @e_vendeur1, '2026-01-18', 'Cash payment', @pay);

-- Order 2: Hotel Al Shams - curtains + cushions -> paid in 3 monthly instalments
CALL sp_creer_commande(@c9, '2026-01-12', '12 rooms - blackout curtains and sheers', @cmd2);
CALL sp_ajouter_produit_commande(@cmd2, 8, 60, 'Height 2.60 m');
CALL sp_ajouter_produit_commande(@cmd2, 9, 60, 'Height 2.60 m');
CALL sp_ajouter_produit_commande(@cmd2, 12, 24, NULL);
UPDATE commande SET num_frs = @f_akkar WHERE num_cmd = @cmd2;
CALL sp_enregistrer_production(8, @cmd2, 60, '2026-01-22',
     JSON_ARRAY(JSON_OBJECT('num_mat', 4, 'qte', 65), JSON_OBJECT('num_mat', 6, 'qte', 4)),
     JSON_ARRAY(JSON_OBJECT('num_emp', @e_coupeur, 'qte', 20), JSON_OBJECT('num_emp', @e_couturiere, 'qte', 40)), @p3);
CALL sp_enregistrer_production(9, @cmd2, 60, '2026-01-26',
     JSON_ARRAY(JSON_OBJECT('num_mat', 5, 'qte', 65), JSON_OBJECT('num_mat', 7, 'qte', 6)),
     JSON_ARRAY(JSON_OBJECT('num_emp', @e_brodeuse, 'qte', 30), JSON_OBJECT('num_emp', @e_couturiere, 'qte', 30)), @p4);
CALL sp_enregistrer_production(12, @cmd2, 24, '2026-01-27',
     JSON_ARRAY(JSON_OBJECT('num_mat', 3, 'qte', 12), JSON_OBJECT('num_mat', 10, 'qte', 24), JSON_OBJECT('num_mat', 7, 'qte', 2)),
     JSON_ARRAY(JSON_OBJECT('num_emp', @e_tailleur2, 'qte', 24)), @p5);
CALL sp_facturer_commande(@cmd2, 'USD', 1, @e_vendeur2, '2026-01-30', @fac2);   -- 1320 + 1080 + 360 = 2760 USD
CALL sp_enregistrer_paiement(@fac2, 1000.00, 'USD', NULL, 'CHEQUE',   @e_vendeur2, '2026-01-30', 'Instalment 1/3', @pay);
CALL sp_enregistrer_paiement(@fac2, 1000.00, 'USD', NULL, 'CHEQUE',   @e_vendeur2, '2026-02-28', 'Instalment 2/3', @pay);
CALL sp_enregistrer_paiement(@fac2,  760.00, 'USD', NULL, 'VIREMENT', @e_comptable, '2026-03-30', 'Instalment 3/3', @pay);

-- Order 3: Georges - wedding dress -> USD invoice, paid partly in USD, partly in LBP
CALL sp_creer_commande(@c3, '2026-01-20', 'Made-to-measure wedding dress - fitting on 10/02', @cmd3);
CALL sp_ajouter_produit_commande(@cmd3, 4, 1, 'Size 38, 1.5 m train');
UPDATE commande SET num_frs = @f_orient WHERE num_cmd = @cmd3;
CALL sp_enregistrer_production(4, @cmd3, 1, '2026-02-12',
     JSON_ARRAY(JSON_OBJECT('num_mat', 8, 'qte', 8), JSON_OBJECT('num_mat', 9, 'qte', 12), JSON_OBJECT('num_mat', 2, 'qte', 5), JSON_OBJECT('num_mat', 10, 'qte', 1)),
     JSON_ARRAY(JSON_OBJECT('num_emp', @e_tailleur1, 'qte', 1)), @p6);
CALL sp_facturer_commande(@cmd3, 'USD', 1, @e_vendeur1, '2026-02-14', @fac3);   -- 950 USD
CALL sp_enregistrer_paiement(@fac3, 500.00,     'USD', NULL,         'ESPECES', @e_vendeur1, '2026-02-14', 'Deposit', @pay);
CALL sp_enregistrer_paiement(@fac3, 8950000.00, 'LBP', @usd_par_lbp, 'ESPECES', @e_vendeur1, '2026-02-20', 'Paid in LBP (= 100 USD)', @pay);
-- remaining: 350 USD

-- Order 4: Al Amal School - school uniforms -> invoiced in LBP, paid in 2 instalments
CALL sp_creer_commande(@c10, '2026-02-01', 'Back to school - embroidered logo', @cmd4);
CALL sp_ajouter_produit_commande(@cmd4, 6, 40, 'Sizes 6 to 12 years');
CALL sp_ajouter_produit_commande(@cmd4, 7, 25, 'Sizes 14 to 16 years');
UPDATE commande SET num_frs = @f_akkar WHERE num_cmd = @cmd4;
CALL sp_enregistrer_production(6, @cmd4, 40, '2026-02-15',
     JSON_ARRAY(JSON_OBJECT('num_mat', 1, 'qte', 48), JSON_OBJECT('num_mat', 11, 'qte', 4), JSON_OBJECT('num_mat', 6, 'qte', 3), JSON_OBJECT('num_mat', 7, 'qte', 2)),
     JSON_ARRAY(JSON_OBJECT('num_emp', @e_coupeur, 'qte', 10), JSON_OBJECT('num_emp', @e_couturiere, 'qte', 20), JSON_OBJECT('num_emp', @e_repasseur, 'qte', 10)), @p7);
CALL sp_enregistrer_production(7, @cmd4, 25, '2026-02-18',
     JSON_ARRAY(JSON_OBJECT('num_mat', 1, 'qte', 35), JSON_OBJECT('num_mat', 11, 'qte', 3), JSON_OBJECT('num_mat', 6, 'qte', 2)),
     JSON_ARRAY(JSON_OBJECT('num_emp', @e_tailleur2, 'qte', 15), JSON_OBJECT('num_emp', @e_apprenti, 'qte', 10)), @p8);
CALL sp_facturer_commande(@cmd4, 'LBP', @taux_lbp, @e_vendeur2, '2026-02-20', @fac4);  -- (40*28 + 25*32) * 89500 = 171 840 000 LBP
CALL sp_enregistrer_paiement(@fac4, 100000000.00, 'LBP', NULL, 'CHEQUE',  @e_vendeur2, '2026-02-20', 'First instalment', @pay);
CALL sp_enregistrer_paiement(@fac4,  71840000.00, 'LBP', NULL, 'ESPECES', @e_vendeur2, '2026-03-05', 'Balance', @pay);

-- Order 5: Sara - evening dress -> invoiced, NOT paid yet
CALL sp_creer_commande(@c4, '2026-02-25', NULL, @cmd5);
CALL sp_ajouter_produit_commande(@cmd5, 3, 1, 'Size S, silver beads');
CALL sp_enregistrer_production(3, @cmd5, 1, '2026-03-04',
     JSON_ARRAY(JSON_OBJECT('num_mat', 2, 'qte', 4), JSON_OBJECT('num_mat', 10, 'qte', 1)),
     JSON_ARRAY(JSON_OBJECT('num_emp', @e_couturiere, 'qte', 1)), @p9);
CALL sp_facturer_commande(@cmd5, 'USD', 1, @e_vendeur1, '2026-03-06', @fac5);

-- Order 6: Nour - sofa cover + tablecloth -> paid by card
CALL sp_creer_commande(@c6, '2026-03-01', 'Beige velvet', @cmd6);
CALL sp_ajouter_produit_commande(@cmd6, 10, 1, NULL);
CALL sp_ajouter_produit_commande(@cmd6, 11, 1, 'Red cross-stitch embroidery');
CALL sp_enregistrer_production(10, @cmd6, 1, '2026-03-08',
     JSON_ARRAY(JSON_OBJECT('num_mat', 3, 'qte', 9), JSON_OBJECT('num_mat', 10, 'qte', 3)),
     JSON_ARRAY(JSON_OBJECT('num_emp', @e_tailleur2, 'qte', 1)), @p10);
CALL sp_enregistrer_production(11, @cmd6, 1, '2026-03-09',
     JSON_ARRAY(JSON_OBJECT('num_mat', 1, 'qte', 3), JSON_OBJECT('num_mat', 7, 'qte', 1)),
     JSON_ARRAY(JSON_OBJECT('num_emp', @e_brodeuse, 'qte', 1)), @p11);
CALL sp_facturer_commande(@cmd6, 'USD', 1, @e_vendeur2, '2026-03-10', @fac6);   -- 225 USD
CALL sp_enregistrer_paiement(@fac6, 225.00, 'USD', NULL, 'CARTE', @e_vendeur2, '2026-03-10', NULL, @pay);

-- Order 7: Mona - baby sleeping bags -> in production
CALL sp_creer_commande(@c2, '2026-03-12', 'Embroidered name: Yara', @cmd7);
CALL sp_ajouter_produit_commande(@cmd7, 13, 2, NULL);
CALL sp_enregistrer_production(13, @cmd7, 1, '2026-03-16',
     JSON_ARRAY(JSON_OBJECT('num_mat', 1, 'qte', 1.5)),
     JSON_ARRAY(JSON_OBJECT('num_emp', @e_brodeuse, 'qte', 1)), @p12);

-- Order 8: Ahmad - shirts -> waiting
CALL sp_creer_commande(@c5, '2026-03-20', NULL, @cmd8);
CALL sp_ajouter_produit_commande(@cmd8, 5, 3, 'Collar 41');

-- Order 9: Lina - cancelled before production
CALL sp_creer_commande(@c8, '2026-03-02', NULL, @cmd9);
CALL sp_ajouter_produit_commande(@cmd9, 14, 1, NULL);
CALL sp_changer_statut_commande(@cmd9, 'ANNULEE');

-- -----------------------------------------------------------------------------
-- Bank: opening balances of the company accounts (1 Jan 2026)
-- -----------------------------------------------------------------------------
INSERT INTO transaction_bancaire (date_trans, valeur_trans, id_type, id_arg, id_brh, reference) VALUES
    ('2026-01-01',     25000.00, fn_id_type_transaction('SOLDE_INITIAL'), fn_id_argent('USD'), 1, 'OPENING-2026'),
    ('2026-01-01',     12000.00, fn_id_type_transaction('SOLDE_INITIAL'), fn_id_argent('USD'), 3, 'OPENING-2026'),
    ('2026-01-01',      6000.00, fn_id_type_transaction('SOLDE_INITIAL'), fn_id_argent('USD'), 5, 'OPENING-2026'),
    ('2026-01-01', 250000000.00, fn_id_type_transaction('SOLDE_INITIAL'), fn_id_argent('LBP'), 3, 'OPENING-2026');

-- -----------------------------------------------------------------------------
-- Bank: deposits of client payments (end of each month) and supplier payments
-- -----------------------------------------------------------------------------
CALL sp_deposer_paiements(1, '2026-01-31', @nb);
CALL sp_deposer_paiements(1, '2026-02-28', @nb);
-- (March payments are still in the cash register -> see v_caisse_non_deposee)

CALL sp_payer_fournisseur(@f_akkar,  2000.00, 'USD', 'VIREMENT', @e_comptable, 1, '2026-01-25', 'Delivery note 1 - deposit', @pay);
CALL sp_payer_fournisseur(@f_fildor,  535.00, 'USD', 'VIREMENT', @e_comptable, 1, '2026-01-28', 'Delivery note 2 - balance', @pay);
CALL sp_payer_fournisseur(@f_orient, 1300.00, 'USD', 'VIREMENT', @e_comptable, 4, '2026-02-05', 'Delivery note 3 - balance', @pay);
CALL sp_payer_fournisseur(@f_akkar, 35800000.00, 'LBP', 'ESPECES', @e_acheteur, NULL, '2026-02-10', 'Delivery note 5 - cash', @pay);

-- -----------------------------------------------------------------------------
-- Salaries (transfer to each employee's bank account)
-- -----------------------------------------------------------------------------
CALL sp_payer_salaires('2026-01-01', '2026-01-31', @nb);
CALL sp_payer_salaires('2026-02-01', '2026-02-28', @nb);
CALL sp_payer_salaires('2026-03-01', '2026-03-31', @nb);
