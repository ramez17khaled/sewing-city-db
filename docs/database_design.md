# Database design

This document links the analysis of the project (MCD / MLD / data dictionary)
to the SQL implementation.

## Entity-relationship diagram

```mermaid
erDiagram
    PAYS ||--o{ PROVINCE : situe
    PROVINCE ||--o{ VILLE : existe
    VILLE ||--o{ RUE : "se trouve"
    RUE ||--o{ PERSONNE : vivre

    PERSONNE ||--o| CLIENT : "est (XT)"
    PERSONNE ||--o| FOURNISSEUR : "est (XT)"
    PERSONNE ||--o| EMPLOYE : "est (XT)"

    SPECIALISATION ||--o{ EMPLOYE : avoir
    DEPARTEMENT ||--o{ EMPLOYE : travail
    BRANCHE |o--o{ EMPLOYE : "compte salaire"

    MODELE ||--o{ PRODUIT : accomplir
    GROUPE_AGE ||--o{ PRODUIT : appartenir
    CATEGORIE ||--o{ PRODUIT : assigne
    COULEUR ||--o{ PRODUIT : a

    CLIENT ||--o{ COMMANDE : livre
    FOURNISSEUR |o--o{ COMMANDE : faire
    COMMANDE ||--|{ COMMANDE_PRODUIT : contient
    PRODUIT ||--o{ COMMANDE_PRODUIT : commande

    COMMANDE ||--o{ FACTURE : facturee
    FACTURE ||--|{ FACTURE_LIGNE : contient
    PRODUIT ||--o{ FACTURE_LIGNE : execut
    ARGENT ||--o{ FACTURE : devise

    FACTURE |o--o{ PAIEMENT : "asso 27"
    FOURNISSEUR |o--o{ PAIEMENT : "document de recu"
    EMPLOYE ||--o{ PAIEMENT : pour
    TRANSACTION_BANCAIRE |o--o{ PAIEMENT : ramasser
    ARGENT ||--o{ PAIEMENT : devise

    TYPE_TRANSACTION ||--o{ TRANSACTION_BANCAIRE : nature
    ARGENT ||--o{ TRANSACTION_BANCAIRE : en
    BRANCHE ||--o{ TRANSACTION_BANCAIRE : dans
    BANQUE ||--o{ BRANCHE : de
    EMPLOYE |o--o{ TRANSACTION_BANCAIRE : "virement salaire"

    MARQUE ||--o{ MATIERE_PREMIERE : construit
    UNITE_MESURE ||--o{ MATIERE_PREMIERE : mesure
    FOURNISSEUR ||--o{ BON_LIVRAISON : livre
    BON_LIVRAISON ||--|{ BON_LIVRAISON_LIGNE : contient
    MATIERE_PREMIERE ||--o{ BON_LIVRAISON_LIGNE : livree

    PRODUIT ||--o{ PRODUCTION : fabrique
    COMMANDE |o--o{ PRODUCTION : pour
    PRODUCTION ||--o{ PRODUCTION_MATIERE : utilise
    MATIERE_PREMIERE ||--o{ PRODUCTION_MATIERE : utilisee
    EMPLOYE ||--o{ EMPLOYE_PRODUCTION : produire
    PRODUCTION ||--o{ EMPLOYE_PRODUCTION : realisee

    PERSONNE {
        int num_pers PK
        varchar prenom_pers
        varchar nom_pers
        varchar phone_pers
        varchar email_pers
        int num_rue FK
        enum type_pers
    }
    EMPLOYE {
        int num_emp PK
        varchar prenom_pere_emp
        date datenais_emp
        int num_spec FK
        int id_dept FK
        decimal salaire_base
    }
    PRODUIT {
        int num_prd PK
        varchar nom_prd
        int num_mod FK
        int num_grp FK
        int num_catg FK
        int num_coul FK
        decimal prix_unitaire
    }
    COMMANDE {
        int num_cmd PK
        date date_cmd
        int num_client FK
        int num_frs FK
        enum statut
    }
    FACTURE {
        int num_facture PK
        date date_facture
        int num_cmd FK
        int id_arg FK
        int num_trans FK
    }
    PAIEMENT {
        int num_paie PK
        decimal montant_paie
        date date_paie
        varchar desc_paie
        int num_facture FK
        int num_frs FK
        int num_emp FK
        int num_trans FK
    }
    TRANSACTION_BANCAIRE {
        int num_trans PK
        date date_trans
        decimal valeur_trans
        int id_type FK
        int id_arg FK
        int id_brh FK
    }
```

## MLD → SQL tables

| MLD relation | SQL table | Notes |
|---|---|---|
| Pays (Num_pays, Nom_pays) | `pays` | |
| Province (Num_Prov, Nom_Prov, #Num_Pays) | `province` | |
| Ville (Num_vil, nom_vil, #Num_Prov) | `ville` | |
| Rue (Num_Rue, Nom_Rue, #Num_vil) | `rue` | |
| Personne (Num_Pers, …, #Num_Rue) | `personne` | + `type_pers` to enforce the XT partition |
| Client (#Num_Client) | `client` | |
| Fournisseur (#Num_Frs) | `fournisseur` | + `raison_sociale` (company name) |
| Employe (#Num_Emp, Prenom_Pere_Emp, DatNais_Emp, #Num_Spec, #ID_dept) | `employe` | + hiring date, salary, salary currency, bank branch & account (needed for salary transfers) |
| Specialisation (Num_Spec, Nom_Spec) | `specialisation` | |
| Dept (ID_dept, Nom_dept) | `departement` | |
| Couleur / Categorie / Grp d age / Modele | `couleur`, `categorie`, `groupe_age`, `modele` | |
| Produit (Num_Prd, Nom_Prd, #Num_Mod, #Num_Grp, #Num_Catg, #Num_Coul) | `produit` | + catalogue price (the sale invoice must show the price) |
| Commandes (Num_Cmd, date_Cmd, #Num_Client, #Num_Frs) | `commande` | + order status, remark. `num_frs` optional (assigned by the purchasing dept) |
| Commande produit (Qté, #Num_Prd, #Num_Cmd) | `commande_produit` | + characteristics chosen by the client |
| Facture (Num_Facture, Date_Facture, #Num_trans, #Num_Frs) | `facture` + `facture_ligne` | see deviations below |
| Paiement (Num_Paie, montant, date, desc, #Num_trans, #Num_Frs, #Num_Emp) | `paiement` | + `num_facture` (Asso 27), payment method, currency, exchange rate |
| Banque (ID_Bq, Nom_Bq) | `banque` | |
| Branche (ID_brh, Nom_brh, Phone_brh, #ID_Bq) | `branche` | |
| Argent (ID_arg, Desc_arg) | `argent` | + ISO code (USD, LBP…) |
| Type transaction (ID_type, Desc_type) | `type_transaction` | + stable code and direction (in / out) |
| Transaction (Num_trans, Date_trans, Valeur_trans, #ID_type, #ID_arg, #ID_brh) | `transaction_bancaire` | `TRANSACTION` is an SQL keyword. + salary beneficiary & month |
| Unite mesure (Num_UnitM, Desc_UnitM) | `unite_mesure` | + symbol |
| Marque (Num_marq, Nom_marq) | `marque` | |
| Mat-1er (Num_Mat-1er, Nom, Desc) | `matiere_premiere` | + `#num_marq` (construit) and `#num_unitm` (mesure) from the MCD, re-order threshold |
| Production (Num_prod, Date_prod) | `production` | + product made, quantity, related order |
| Production Mat-1er (Qte, #Num_prod, #Num_Mat-1er) | `production_matiere` | |
| Employe production (Qte, #Num_Emp, #Num_Prod) | `employe_production` | |

### Added tables (from the business rules, not drawn in the MCD)

| Table | Why |
|---|---|
| `bon_livraison`, `bon_livraison_ligne` | The rules describe the supplier's *bon de livraison* (products, description, price, quantities, measures, number, date). Also gives the raw-material stock. |
| `facture_ligne` | An invoice can contain several products with their price. |
| `entreprise` | Company phones must be printed on sale invoices. |
| `journal_audit` | Audit trail for money operations (filled by triggers, with the web user's login). |
| `utilisateur` | Web interface accounts (role, scrypt password hash, lock, forced password change), managed by the company administrator. |
| `journal_connexion` | Security log: logins, failures, locks, account changes. |
| `version_schema`, `migration_appliquee` | Installed version history and applied migrations, used by `scripts/upgrade.sh`. |

### Deviations from the MLD (and why)

1. **`Facture.Num_Frs` → `facture.num_cmd`.** A *facture de vente* is issued to a
   **client**; the client is reached through the order. Supplier documents are
   the delivery note and the supplier payment (`paiement.num_frs`).
2. **`paiement.num_facture` added.** The MCD association *Asso 27* (Facture 1,n —
   Paiement 1,1) was missing in the MLD. It is what allows paying an invoice
   in several instalments.
3. **Sizes.** A few sizes of the data dictionary were too small for real data
   and were enlarged (e.g. `Nom_rue` 15 → 50, `Nom_dept` 12 → 30). Phone
   numbers are stored as text (`VARCHAR(20)`) to keep leading zeros and `+`.
4. **Money** uses `DECIMAL(15,2)` (never `FLOAT`), large enough for LBP amounts.

## Business rules → implementation

| Rule (analysis) | Where |
|---|---|
| A client orders products with chosen characteristics | `commande`, `commande_produit.caracteristiques`, `sp_creer_commande`, `sp_ajouter_produit_commande` |
| The purchasing dept contacts suppliers for raw materials | `commande.num_frs`, `bon_livraison` |
| Supplier receipt (payment to the supplier, 1 copy) | `paiement.num_frs`, `sp_payer_fournisseur` |
| Supplier *bon de livraison* (1 copy) | `bon_livraison`, `bon_livraison_ligne` |
| The tailor sews the product | `production`, `production_matiere`, `employe_production`, `sp_enregistrer_production` (checks stock) |
| Sales dept sells and issues the invoice (2 copies) | `facture.nb_copies = 2`, trigger: issuer must be in *Vente*, `sp_facturer_commande`, `v_facture_imprimable` |
| Pay at once or in several months | several `paiement` rows per invoice, trigger forbids paying more than the balance |
| Several payment methods (cash, cheque…) and currencies ($, LL…) | `paiement.mode_paie`, `paiement.id_arg`, `paiement.taux_change` |
| Money received is transferred to the bank | `sp_deposer_paiements` (one deposit per currency), `paiement.num_trans` |
| Salaries are transferred to each employee's bank account | `employe.id_brh/num_compte`, `sp_payer_salaires` (one per employee per month, safe to re-run) |
| A person is client, supplier **or** employee (XT) | `personne.type_pers` + composite foreign keys |

## Conventions

- Table and column names follow the original analysis (MCD / MLD, in French),
  lowercase `snake_case`; everything users see (interface, messages, data) is in English.
- Constraint names: `pk_`, `fk_`, `uq_`, `ck_`, indexes `ix_`.
- Every foreign key is `ON DELETE RESTRICT`: deactivate rows (`actif = 0`)
  instead of deleting them.
- Business errors raise `SQLSTATE '45000'` with an explicit message.
- Every function, procedure, trigger and view is created with
  `DEFINER = 'sc_owner'@'localhost'` (a locked account with data rights on
  this database only). Grants and the security model: `SECURITY.md`.
