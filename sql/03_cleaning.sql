-- 03: Cleaning. Builds clean tables from dld_sales_raw. Raw table is untouched.
-- Scope: residential flats and villas, 3 main sale procedures.
-- Decisions are documented in 02_data_quality_checks.sql.

DROP TABLE IF EXISTS dld_sales_clean, dld_sales_excluded,
                     dld_sales_flagged, dld_area_median, dld_sales_scoped;

-- Step 1: scope, remove duplicates, convert types, add derived columns.
-- DISTINCT collapses the duplicate pairs, which differ only in nearest_* columns.
CREATE TABLE dld_sales_scoped AS
SELECT DISTINCT
    transaction_number,
    instance_date::timestamp                                   AS sale_ts,
    instance_date::timestamp::date                             AS sale_date,
    DATE_TRUNC('month', instance_date::timestamp)::date        AS sale_month,
    procedure_en                                               AS procedure_type,
    is_offplan_en                                              AS market_status,
    is_free_hold_en                                            AS tenure,
    UPPER(TRIM(area_en))                                       AS area_name,
    NULLIF(TRIM(project_en), '')                               AS project,
    prop_sb_type_en                                            AS property_type,
    NULLIF(rooms_en, '')                                       AS rooms,
    CASE WHEN rooms_en = 'Studio' THEN 0
         WHEN rooms_en ~ '^[0-9]+ B/R$' THEN SPLIT_PART(rooms_en, ' ', 1)::int
    END                                                        AS bedrooms,
    trans_value::numeric                                       AS price_aed,
    actual_area::numeric                                       AS size_sqm,
    ROUND(trans_value::numeric / NULLIF(actual_area::numeric, 0), 2)            AS price_per_sqm,
    ROUND(trans_value::numeric / NULLIF(actual_area::numeric * 10.7639, 0), 2)  AS price_per_sqft
FROM dld_sales_raw
WHERE procedure_en IN ('Sell - Pre registration', 'Sale', 'Delayed Sell')
  AND ((prop_type_en = 'Unit'     AND prop_sb_type_en = 'Flat')
    OR (prop_type_en = 'Building' AND prop_sb_type_en = 'Villa'))
  AND actual_area::numeric > 0;

-- Step 2: median price per sqm for each area (used for the outlier rules).
CREATE TABLE dld_area_median AS
SELECT area_name,
       COUNT(*) AS n_area,
       (PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY price_per_sqm))::numeric AS median_ppsqm
FROM dld_sales_scoped
GROUP BY area_name;

-- Step 3: flag outliers, with the reason.
CREATE TABLE dld_sales_flagged AS
SELECT s.*, m.n_area, m.median_ppsqm,
    CASE
        WHEN s.price_per_sqm < 3000
            THEN 'low: under AED 3,000 per sqm'
        WHEN m.n_area >= 30 AND s.price_per_sqm < 0.25 * m.median_ppsqm
            THEN 'low: under 25% of area median'
        WHEN s.price_per_sqm >= 100000 AND s.price_per_sqm > 8 * m.median_ppsqm
            THEN 'high: >= AED 100,000 per sqm and > 8x area median'
    END AS exclusion_reason
FROM dld_sales_scoped s
JOIN dld_area_median m USING (area_name);

-- Step 4: split into the clean table and an audit table of excluded rows.
CREATE TABLE dld_sales_clean AS
SELECT transaction_number, sale_ts, sale_date, sale_month, procedure_type,
       market_status, tenure, area_name, project, property_type, rooms,
       bedrooms, price_aed, size_sqm, price_per_sqm, price_per_sqft
FROM dld_sales_flagged
WHERE exclusion_reason IS NULL;

CREATE TABLE dld_sales_excluded AS
SELECT * FROM dld_sales_flagged WHERE exclusion_reason IS NOT NULL;

-- A primary key proves there is exactly one row per transaction.
ALTER TABLE dld_sales_clean ADD PRIMARY KEY (transaction_number);

SELECT table_name
FROM information_schema.tables
WHERE table_schema = 'public' AND table_name LIKE 'dld_%'
ORDER BY table_name;

-- V1. Row counts at each stage
SELECT 'raw' AS stage, COUNT(*) AS n FROM dld_sales_raw
UNION ALL SELECT 'scoped + deduped', COUNT(*) FROM dld_sales_scoped
UNION ALL SELECT 'excluded', COUNT(*) FROM dld_sales_excluded
UNION ALL SELECT 'clean', COUNT(*) FROM dld_sales_clean;

-- V2. Why were rows excluded?
SELECT exclusion_reason, COUNT(*) AS n
FROM dld_sales_excluded
GROUP BY 1 ORDER BY n DESC;

-- V3. Sanity check on the clean table
SELECT market_status, property_type, COUNT(*) AS n,
       ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY price_aed)::numeric) AS median_price,
       ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY price_per_sqft)::numeric) AS median_price_per_sqft
FROM dld_sales_clean
GROUP BY 1, 2 ORDER BY 1, 2;

-- Result: raw 135,987 -> scoped + deduped 112,820 -> clean 112,148.
-- Excluded 672 rows (0.6%): 603 under AED 3,000/sqm, 65 under 25% of area
-- median, 4 extreme high-end errors. Clean table has one row per transaction
-- (primary key accepted). Median price/sqft: ready flats ~1,431, ready
-- villas ~1,564, off-plan flats ~1,779, off-plan villas ~1,822.