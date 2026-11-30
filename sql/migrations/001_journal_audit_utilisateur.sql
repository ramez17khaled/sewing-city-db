-- 001 - journal_audit.utilisateur now stores "login (mysql_user@host)":
--       wider column and USER() (real session user) as default.
USE sewing_city;
ALTER TABLE journal_audit
    MODIFY utilisateur VARCHAR(400) NOT NULL DEFAULT (USER());
