-- =============================================================================
--  SEWING CITY - Information system database
--  00_create_database.sql : (re)creates the database
--  Target : MySQL 8.0.16+ (CHECK constraints are enforced from 8.0.16)
--
--  WARNING: this script DROPS the existing `sewing_city` database.
-- =============================================================================

SET NAMES utf8mb4 COLLATE utf8mb4_0900_ai_ci;

DROP DATABASE IF EXISTS sewing_city;

CREATE DATABASE sewing_city
    CHARACTER SET utf8mb4
    COLLATE utf8mb4_0900_ai_ci;

USE sewing_city;
