-- 002 - The interface is in English: the departments used by the business
--       rules (invoice issuer = Sales...) get their English names.
--       Other reference values belong to the company and are not changed.
USE sewing_city;
UPDATE departement SET nom_dept = 'Purchasing' WHERE nom_dept = 'Achat';
UPDATE departement SET nom_dept = 'Sales'      WHERE nom_dept = 'Vente';
UPDATE departement SET nom_dept = 'Accounting' WHERE nom_dept = 'Comptabilité';
