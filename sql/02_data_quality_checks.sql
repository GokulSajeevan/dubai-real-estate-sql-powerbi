-- 02: Data quality checks on dld_sales_raw
-- Source: Dubai Land Department sales transactions, 1 Jan - 3 Nov 2026
-- Purpose: understand problems in the raw data BEFORE cleaning. Read-only.

-- 1. Row count (expected: 135,987)
SELECT COUNT(*) AS total_rows FROM dld_sales_raw;

-- 2. Duplicate transaction numbers
SELECT transaction_number, COUNT(*) AS n
FROM dld_sales_raw
GROUP BY transaction_number
HAVING COUNT(*) > 1
ORDER BY n DESC;

-- 3. Are the duplicates exact copies on key columns?
SELECT COUNT(*) AS exact_duplicate_groups
FROM (
    SELECT 1
    FROM dld_sales_raw
    GROUP BY transaction_number, instance_date, procedure_en, area_en,
             prop_sb_type_en, trans_value, actual_area, rooms_en, project_en
    HAVING COUNT(*) > 1
) d;

-- 3b. Rows that share a transaction number, side by side
SELECT *
FROM dld_sales_raw
WHERE transaction_number IN (
    SELECT transaction_number
    FROM dld_sales_raw
    GROUP BY transaction_number
    HAVING COUNT(*) > 1
)
ORDER BY transaction_number, instance_date;

-- 3c. Identical on every column except nearest metro/mall/landmark?
SELECT COUNT(*) AS identical_except_landmarks
FROM (
    SELECT 1
    FROM dld_sales_raw
    GROUP BY transaction_number, instance_date, group_en, procedure_en,
             is_offplan_en, is_free_hold_en, usage_en, area_en, prop_type_en,
             prop_sb_type_en, trans_value, procedure_area, actual_area,
             rooms_en, parking, total_buyer, total_seller,
             master_project_en, project_en
    HAVING COUNT(*) > 1
) d;
-- Finding: 25 transaction numbers appear twice. Rows are identical on all
-- sale attributes (price, size, unit, date, area, project) and differ only
-- in nearest_metro_en (24 pairs) or nearest_mall_en (1 pair).
-- Decision: treat as duplicate records of the same sale; keep one row per
-- transaction_number in the cleaned table. Do not use nearest_* columns
-- in the analysis.

-- 4. Empty values per column
SELECT
    COUNT(*) FILTER (WHERE prop_sb_type_en   = '') AS empty_prop_subtype,
    COUNT(*) FILTER (WHERE rooms_en          = '') AS empty_rooms,
    COUNT(*) FILTER (WHERE parking           = '') AS empty_parking,
    COUNT(*) FILTER (WHERE project_en        = '') AS empty_project,
    COUNT(*) FILTER (WHERE master_project_en = '') AS empty_master_project,
    COUNT(*) FILTER (WHERE procedure_area    = '') AS empty_procedure_area,
    COUNT(*) FILTER (WHERE actual_area       = '') AS empty_actual_area
FROM dld_sales_raw;
-- Finding: master_project_en is 99.6% empty -> drop.
-- parking and nearest_* columns are not needed -> exclude from clean table.
-- procedure_area has 2 blanks; actual_area has none -> use actual_area for size.

-- 5a. Types of sale procedure
SELECT procedure_en, COUNT(*) AS n
FROM dld_sales_raw
GROUP BY procedure_en
ORDER BY n DESC;

-- 5b. How do procedure types differ? (flats and villas only)
SELECT procedure_en,
       is_offplan_en,
       COUNT(*) AS n,
       ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY trans_value::numeric)) AS median_price,
       ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP (
             ORDER BY trans_value::numeric / NULLIF(actual_area::numeric, 0))) AS median_price_per_sqm
FROM dld_sales_raw
WHERE usage_en = 'Residential'
  AND prop_sb_type_en IN ('Flat', 'Villa')
GROUP BY procedure_en, is_offplan_en
ORDER BY n DESC;
-- Finding: three procedures make up ~97% of rows (Sell - Pre registration,
-- Sale, Delayed Sell) and have plausible market prices.
-- Development registrations are ~35-50% cheaper per sqm (likely developer
-- registrations, not market sales); lease-to-own / payment plan are <1%.
-- Decision: keep the three main procedures; exclude all others.
-- Delayed Sell prices behave like off-plan (AED ~18k/sqm vs ~15k for Sale):
-- keep it labelled separately via procedure_en.

-- 5c. Property types and usage (3 main procedures only)
SELECT usage_en, prop_type_en, prop_sb_type_en, COUNT(*) AS n
FROM dld_sales_raw
WHERE procedure_en IN ('Sell - Pre registration', 'Sale', 'Delayed Sell')
GROUP BY usage_en, prop_type_en, prop_sb_type_en
ORDER BY n DESC;
-- Finding: usage_en = 'Residential' also contains offices, shops, hotel
-- rooms and land, so it is NOT a reliable filter for homes.
-- 1,589 blank prop_sb_type_en rows are all Land.
-- 113 rows have subtype 'Villa' but type 'Land' (empty plots, not villas).
-- Decision: analysis scope = (prop_type 'Unit' + subtype 'Flat')
--                         OR (prop_type 'Building' + subtype 'Villa')
-- 112,843 rows before dedupe and outlier removal.

-- 6. Date range
SELECT MIN(instance_date::timestamp) AS first_txn,
       MAX(instance_date::timestamp) AS last_txn
FROM dld_sales_raw;

-- 7. Price and size distribution (analysis scope only)
SELECT
    COUNT(*) AS n,
    MIN(trans_value::numeric) AS min_price,
    PERCENTILE_CONT(0.01) WITHIN GROUP (ORDER BY trans_value::numeric) AS p01_price,
    PERCENTILE_CONT(0.50) WITHIN GROUP (ORDER BY trans_value::numeric) AS median_price,
    PERCENTILE_CONT(0.99) WITHIN GROUP (ORDER BY trans_value::numeric) AS p99_price,
    MAX(trans_value::numeric) AS max_price,
    MIN(actual_area::numeric) AS min_area,
    MAX(actual_area::numeric) AS max_area
FROM dld_sales_raw
WHERE procedure_en IN ('Sell - Pre registration', 'Sale', 'Delayed Sell')
  AND ((prop_type_en = 'Unit'     AND prop_sb_type_en = 'Flat')
    OR (prop_type_en = 'Building' AND prop_sb_type_en = 'Villa'));

-- 7b. The 10 cheapest and 10 most expensive rows
(
  SELECT 'cheapest' AS bucket, transaction_number, area_en, prop_sb_type_en,
         procedure_en, trans_value::numeric AS price,
         actual_area::numeric AS area_sqm,
         ROUND(trans_value::numeric / NULLIF(actual_area::numeric, 0)) AS price_per_sqm
  FROM dld_sales_raw
  WHERE procedure_en IN ('Sell - Pre registration', 'Sale', 'Delayed Sell')
    AND ((prop_type_en = 'Unit' AND prop_sb_type_en = 'Flat')
      OR (prop_type_en = 'Building' AND prop_sb_type_en = 'Villa'))
  ORDER BY trans_value::numeric ASC
  LIMIT 10
)
UNION ALL
(
  SELECT 'most expensive', transaction_number, area_en, prop_sb_type_en,
         procedure_en, trans_value::numeric,
         actual_area::numeric,
         ROUND(trans_value::numeric / NULLIF(actual_area::numeric, 0))
  FROM dld_sales_raw
  WHERE procedure_en IN ('Sell - Pre registration', 'Sale', 'Delayed Sell')
    AND ((prop_type_en = 'Unit' AND prop_sb_type_en = 'Flat')
      OR (prop_type_en = 'Building' AND prop_sb_type_en = 'Villa'))
  ORDER BY trans_value::numeric DESC
  LIMIT 10
);
-- Finding: cheapest rows are AED 163 - 3,125 for 37-86 sqm flats (AED 2-83
-- per sqm) -> not real market sales. Most expensive row (AED 919.8M for a
-- 70 sqm Marina flat) is a clear error; others are plausible luxury sales.
-- Price alone is a poor filter; use price per sqm.

-- 7c. Rows per price-per-sqm band
WITH scoped AS (
    SELECT trans_value::numeric / NULLIF(actual_area::numeric, 0) AS ppsqm
    FROM dld_sales_raw
    WHERE procedure_en IN ('Sell - Pre registration', 'Sale', 'Delayed Sell')
      AND ((prop_type_en = 'Unit' AND prop_sb_type_en = 'Flat')
        OR (prop_type_en = 'Building' AND prop_sb_type_en = 'Villa'))
)
SELECT CASE
         WHEN ppsqm < 500     THEN '1: under 500'
         WHEN ppsqm < 1000    THEN '2: 500-999'
         WHEN ppsqm < 2000    THEN '3: 1,000-1,999'
         WHEN ppsqm < 3000    THEN '4: 2,000-2,999'
         WHEN ppsqm < 5000    THEN '5: 3,000-4,999'
         WHEN ppsqm < 8000    THEN '6: 5,000-7,999'
         WHEN ppsqm < 100000  THEN '7: 8,000-99,999'
         WHEN ppsqm < 150000  THEN '8: 100,000-149,999'
         ELSE                      '9: 150,000 and above'
       END AS price_per_sqm_band,
       COUNT(*) AS n
FROM scoped
GROUP BY 1
ORDER BY 1;
-- Finding: price-per-sqm bands (analysis scope, 112,843 rows):
--   98% of rows are AED 8,000-99,999 per sqm.
--   603 rows (0.5%) are under AED 3,000 per sqm (e.g. AED 163 for an 85 sqm
--   flat) -> implausible, nominal transfers or errors.
--   57 rows are over AED 100,000 per sqm: some plausible super-prime deals,
--   at least one clear error (AED 920M for a 70 sqm flat in Dubai Marina).
--   Cutoff decisions pending inspection of the 3,000-4,999 and 100,000+ bands.

-- 7d. Where do the AED 3,000-4,999/sqm rows come from?
SELECT area_en, procedure_en, prop_sb_type_en,
       COUNT(*) AS n,
       ROUND(MIN(trans_value::numeric / NULLIF(actual_area::numeric, 0))) AS min_ppsqm,
       ROUND(MAX(trans_value::numeric / NULLIF(actual_area::numeric, 0))) AS max_ppsqm
FROM dld_sales_raw
WHERE procedure_en IN ('Sell - Pre registration', 'Sale', 'Delayed Sell')
  AND ((prop_type_en = 'Unit' AND prop_sb_type_en = 'Flat')
    OR (prop_type_en = 'Building' AND prop_sb_type_en = 'Villa'))
  AND trans_value::numeric / NULLIF(actual_area::numeric, 0) >= 3000
  AND trans_value::numeric / NULLIF(actual_area::numeric, 0) < 5000
GROUP BY area_en, procedure_en, prop_sb_type_en
ORDER BY n DESC
LIMIT 15;
-- Finding: AED 3,000-4,999/sqm band (198 rows) is mostly International City,
-- Discovery Gardens, Dubai Land Residence (lower-priced areas) -> likely real.
-- A few rows in prime areas (Burj Khalifa, Business Bay) are far below the
-- area norm -> suspect. Decision: use an area-relative rule, see 7e.

-- 7e. Those rows vs their own area's median
WITH scoped AS (
    SELECT area_en,
           trans_value::numeric / NULLIF(actual_area::numeric, 0) AS ppsqm
    FROM dld_sales_raw
    WHERE procedure_en IN ('Sell - Pre registration', 'Sale', 'Delayed Sell')
      AND ((prop_type_en = 'Unit' AND prop_sb_type_en = 'Flat')
        OR (prop_type_en = 'Building' AND prop_sb_type_en = 'Villa'))
),
area_med AS (
    SELECT area_en,
           PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY ppsqm) AS med_ppsqm
    FROM scoped
    GROUP BY area_en
)
SELECT s.area_en,
       COUNT(*) AS n_rows,
       ROUND(MAX(a.med_ppsqm)) AS area_median_ppsqm,
       ROUND(AVG(s.ppsqm)) AS avg_ppsqm_of_these_rows,
       ROUND(AVG(s.ppsqm / a.med_ppsqm) * 100) AS pct_of_area_median
FROM scoped s
JOIN area_med a ON a.area_en = s.area_en
WHERE s.ppsqm >= 3000 AND s.ppsqm < 5000
GROUP BY s.area_en
ORDER BY n_rows DESC
LIMIT 15;
-- Finding: all 15 areas inspected have these rows at 14-56% of the area's
-- median price per sqm -> the AED 3,000-4,999 band is low even for
-- International City. Medians include off-plan sales, so benchmarks may be
-- slightly high. Decision pending: compare candidate rules in 7f.

-- 7f. Rows removed by each candidate low-price rule
WITH scoped AS (
    SELECT area_en,
           trans_value::numeric / NULLIF(actual_area::numeric, 0) AS ppsqm
    FROM dld_sales_raw
    WHERE procedure_en IN ('Sell - Pre registration', 'Sale', 'Delayed Sell')
      AND ((prop_type_en = 'Unit' AND prop_sb_type_en = 'Flat')
        OR (prop_type_en = 'Building' AND prop_sb_type_en = 'Villa'))
),
area_med AS (
    SELECT area_en,
           COUNT(*) AS n_area,
           PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY ppsqm) AS med_ppsqm
    FROM scoped
    GROUP BY area_en
)
SELECT
    COUNT(*) AS total_rows,
    COUNT(*) FILTER (WHERE s.ppsqm < 3000) AS rule_a_under_3000,
    COUNT(*) FILTER (WHERE s.ppsqm < 5000) AS rule_b_under_5000,
    COUNT(*) FILTER (WHERE s.ppsqm < 3000
                        OR (a.n_area >= 30 AND s.ppsqm < 0.35 * a.med_ppsqm)) AS rule_c_under_3000_or_35pct_of_area,
    COUNT(*) FILTER (WHERE s.ppsqm < 3000
                        OR (a.n_area >= 30 AND s.ppsqm < 0.25 * a.med_ppsqm)) AS rule_d_under_3000_or_25pct_of_area
FROM scoped s
JOIN area_med a ON a.area_en = s.area_en;
-- Finding: candidate low-price rules remove 0.5-0.8% of rows (603 to 860).
-- Rule B (<5,000) would cut real International City sales; Rule C (35% of
-- area median) would remove ~257 more rows, many plausibly genuine.
-- Decision: Rule D -> exclude rows with price/sqm < 3,000, or < 25% of
-- the area's median price/sqm (areas with >= 30 transactions only).
-- 668 rows removed (0.59% of 112,843).

-- 7g. Inspect rows above AED 100,000/sqm
WITH scoped AS (
    SELECT transaction_number, instance_date, area_en, project_en,
           prop_sb_type_en, procedure_en,
           trans_value::numeric AS price,
           actual_area::numeric AS area_sqm,
           trans_value::numeric / NULLIF(actual_area::numeric, 0) AS ppsqm
    FROM dld_sales_raw
    WHERE procedure_en IN ('Sell - Pre registration', 'Sale', 'Delayed Sell')
      AND ((prop_type_en = 'Unit' AND prop_sb_type_en = 'Flat')
        OR (prop_type_en = 'Building' AND prop_sb_type_en = 'Villa'))
),
area_med AS (
    SELECT area_en,
           PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY ppsqm) AS med_ppsqm
    FROM scoped
    GROUP BY area_en
)
SELECT s.transaction_number, s.area_en, s.project_en, s.prop_sb_type_en,
       s.procedure_en, s.price, s.area_sqm,
       ROUND(s.ppsqm) AS price_per_sqm,
       ROUND(a.med_ppsqm) AS area_median_ppsqm,
       ROUND((s.ppsqm / a.med_ppsqm)::numeric, 1) AS times_area_median
FROM scoped s
JOIN area_med a ON a.area_en = s.area_en
WHERE s.ppsqm >= 100000
ORDER BY s.ppsqm DESC;
-- Finding: 57 rows >= AED 100,000/sqm. 53 are branded ultra-luxury projects
-- (Aman, Rosewood, Bugatti Residences, Royal Atlantis, etc.), 1.0-5.7x their
-- area median and consistent within each project -> keep.
-- 4 rows are 9.6x-659x area median and far above comparable units
-- (e.g. AED 920M for a 70 sqm Marina flat) -> likely data errors.
-- Decision: exclude rows with price/sqm >= 100,000 AND > 8x area median.

-- 7h. Verify the high-end rule
WITH scoped AS (
    SELECT area_en,
           trans_value::numeric / NULLIF(actual_area::numeric, 0) AS ppsqm
    FROM dld_sales_raw
    WHERE procedure_en IN ('Sell - Pre registration', 'Sale', 'Delayed Sell')
      AND ((prop_type_en = 'Unit' AND prop_sb_type_en = 'Flat')
        OR (prop_type_en = 'Building' AND prop_sb_type_en = 'Villa'))
),
area_med AS (
    SELECT area_en,
           PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY ppsqm) AS med_ppsqm
    FROM scoped
    GROUP BY area_en
)
SELECT
    COUNT(*) FILTER (WHERE s.ppsqm >= 100000 AND s.ppsqm > 8 * a.med_ppsqm) AS rule_removes,
    COUNT(*) FILTER (WHERE s.ppsqm < 100000  AND s.ppsqm > 8 * a.med_ppsqm) AS missed_below_100k
FROM scoped s
JOIN area_med a ON a.area_en = s.area_en;

-- Result: high-end rule removes exactly 4 rows; 0 rows missed below 100,000/sqm.
-- Cleaning decisions are implemented in 03_cleaning.sql.