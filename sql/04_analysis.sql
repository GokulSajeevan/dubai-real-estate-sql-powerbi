-- 04: Analysis of Dubai residential sales (flats and villas), Jan - 3 Nov 2026
-- Source table: dld_sales_clean (built in 03_cleaning.sql)
-- Each query answers one business question; findings are noted below it.

-- Q1. Monthly transactions, total value and median price per sq ft
SELECT sale_month,
       market_status,
       COUNT(*) AS transactions,
       ROUND(SUM(price_aed) / 1000000) AS total_value_m_aed,
       ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY price_per_sqft)::numeric) AS median_ppsqft
FROM dld_sales_clean
GROUP BY sale_month, market_status
ORDER BY sale_month, market_status;
-- Finding: monthly transactions fell from ~14,000 (Jan-Feb) to ~9,300 (Oct),
-- -34%. Off-plan fell 42% (10,588 -> 6,156); ready fell 9% (3,464 -> 3,157).
-- Total value fell from AED ~33bn (Jan) to ~17.7bn (Oct), with a sharp step
-- between Apr (27.9bn) and May (16.1bn). Median price per sq ft is stable:
-- ready ~1,390-1,540, off-plan ~1,710-1,790 after an April peak of 1,928.
-- Nov 2026 contains only 1-3 Nov and should be excluded from trend charts.
-- Average deal size fell while price per sq ft held -> possible shift to
-- smaller units; tested in Q4.

-- Q2. Top 15 areas by number of sales (areas with 100+ sales only)
SELECT area_name,
       COUNT(*) AS transactions,
       ROUND(SUM(price_aed) / 1000000) AS total_value_m_aed,
       ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY price_per_sqft)::numeric) AS median_ppsqft,
       ROUND(100.0 * COUNT(*) FILTER (WHERE market_status = 'Off-Plan') / COUNT(*)) AS pct_offplan
FROM dld_sales_clean
GROUP BY area_name
HAVING COUNT(*) >= 100
ORDER BY transactions DESC
LIMIT 15;
-- Finding: top 15 areas = 59,808 sales (53% of 112,148). Madinat Al Mataar
-- alone has 12,546 sales (11%), 99% off-plan, AED 15.9bn. Seven of the 15
-- are 98-100% off-plan. Highest median price/sqft: Palm Deira (2,795),
-- Al Khairan First (2,622), Business Bay (2,386); lowest: Dubai Sports City
-- (1,292), Dubai Production City (1,350). Busiest areas are mid-priced.
-- Caveat: area medians mix flats/villas and off-plan/ready; see Q3.

-- Q3. Off-plan vs ready price per sq ft within the same area
--     (flats only; areas with 100+ sales in each group)
WITH area_status AS (
    SELECT area_name, market_status,
           COUNT(*) AS n,
           PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY price_per_sqft)::numeric AS med_ppsqft
    FROM dld_sales_clean
    WHERE property_type = 'Flat'
    GROUP BY area_name, market_status
    HAVING COUNT(*) >= 100
)
SELECT o.area_name,
       o.n AS offplan_sales,
       r.n AS ready_sales,
       ROUND(o.med_ppsqft) AS offplan_ppsqft,
       ROUND(r.med_ppsqft) AS ready_ppsqft,
       ROUND(100.0 * (o.med_ppsqft - r.med_ppsqft) / r.med_ppsqft) AS offplan_premium_pct
FROM area_status o
JOIN area_status r
  ON r.area_name = o.area_name AND r.market_status = 'Ready'
WHERE o.market_status = 'Off-Plan'
ORDER BY o.n + r.n DESC
LIMIT 15;
-- Finding: off-plan flats cost more per sq ft than ready flats in all 15
-- areas, by 23% (JVC) to 76% (Motor City), median ~41%. The city-wide gap
-- is only 24% (1,779 vs 1,431), likely because ready stock sits in pricier
-- areas (Marina, Burj Khalifa, Business Bay) and off-plan in cheaper ones.
-- Caveats: off-plan = contract price for unfinished units; "Ready" includes
-- Delayed Sell rows (off-plan-like prices); Dubai Marina off-plan n = 120.

-- Q3b. Off-plan sales by month: Madinat Al Mataar vs all other areas
SELECT sale_month,
       COUNT(*) FILTER (WHERE area_name =  'MADINAT AL MATAAR') AS madinat_al_mataar,
       COUNT(*) FILTER (WHERE area_name <> 'MADINAT AL MATAAR') AS all_other_areas
FROM dld_sales_clean
WHERE market_status = 'Off-Plan'
  AND sale_month < DATE '2026-11-01'
GROUP BY sale_month
ORDER BY sale_month;
-- Finding: Madinat Al Mataar did NOT drive the off-plan decline. Its sales
-- were 664 (Jan) -> 2,621 (Jun) -> 630 (Oct); 54% of its total came in
-- Jun-Aug (launch wave). All other areas fell 9,924 -> 5,526 (-44%), with
-- a -36% step between Apr and May. The Jun-Aug surge masked part of the
-- decline in the headline numbers (-42%).

-- Q4. Off-plan flats: did the mix shift toward smaller / cheaper units?
SELECT sale_month,
       COUNT(*) AS flats_sold,
       ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY size_sqm)::numeric) AS median_size_sqm,
       ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY price_aed)::numeric) AS median_price_aed,
       ROUND(100.0 * COUNT(*) FILTER (WHERE bedrooms IN (0, 1)) / COUNT(bedrooms)) AS pct_studio_or_1bed
FROM dld_sales_clean
WHERE property_type = 'Flat'
  AND market_status = 'Off-Plan'
  AND sale_month < DATE '2026-11-01'
GROUP BY sale_month
ORDER BY sale_month;
-- Finding: off-plan flat mix shifted to smaller units. Median size 76 sqm
-- (Jan) -> 58 (Jul) -> 67 (Oct); median price AED 1.50M -> 0.98M -> 1.16M;
-- studio/1-bed share 67% -> 81% -> 76%. Step change Apr -> May (median
-- price -30%). Price per sq ft stayed flat (Q1), so lower deal values come
-- from smaller units, not discounting. Jun-Aug overlaps the Madinat Al
-- Mataar launch wave; tested in Q4b.

-- Q4b. Is the shift toward smaller units only a Madinat Al Mataar effect?
SELECT sale_month,
       CASE WHEN area_name = 'MADINAT AL MATAAR' THEN 'Madinat Al Mataar'
            ELSE 'All other areas' END AS area_group,
       COUNT(*) AS flats_sold,
       ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY size_sqm)::numeric) AS median_size_sqm,
       ROUND(100.0 * COUNT(*) FILTER (WHERE bedrooms IN (0, 1)) / COUNT(bedrooms)) AS pct_studio_or_1bed
FROM dld_sales_clean
WHERE property_type = 'Flat'
  AND market_status = 'Off-Plan'
  AND sale_month < DATE '2026-11-01'
GROUP BY sale_month, area_group
ORDER BY area_group, sale_month;
-- Finding: the shift to smaller off-plan flats is market-wide but amplified
-- by Madinat Al Mataar. All other areas: median size 76 -> 63 (Jul) -> 68
-- sqm (Oct); studio/1-bed share 68% -> 77% -> 74%; step change Apr -> May.
-- Madinat Al Mataar: median size 73 sqm (Jan-Apr) -> ~35 sqm (May-Oct);
-- studio/1-bed share ~60% -> 85-94%. It was 29% of off-plan flat sales in
-- Jun, so it deepened the mid-year dip in the overall median (58 sqm, Jul).

-- Q5. Top 15 projects by number of sales
SELECT project,
       area_name,
       COUNT(*) AS transactions,
       ROUND(SUM(price_aed) / 1000000) AS total_value_m_aed,
       ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY price_per_sqft)::numeric) AS median_ppsqft,
       ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY size_sqm)::numeric) AS median_size_sqm,
       ROUND(100.0 * COUNT(*) FILTER (WHERE market_status = 'Off-Plan') / COUNT(*)) AS pct_offplan
FROM dld_sales_clean
WHERE project IS NOT NULL
GROUP BY project, area_name
ORDER BY transactions DESC
LIMIT 15;
-- Finding: top 15 projects = 13,458 sales (~12% of market), so sales are
-- spread across many projects. Madinat Al Mataar sales come from several
-- Azizi Venice phases (6 of the top 15, 5,836 sales, ~47% of the area);
-- largest single project: Azizi Venice 14 (1,993 sales). All top 15 are
-- 100% off-plan, and 13 of 15 have a median size of 32-46 sqm (see Q4).
-- By value: Creek Bay (AED 2.28bn, 116 sqm median) > Maybach Six (1.87bn,
-- AED 3,560/sqft) > Eltiera Views (1.69bn) > Azizi Venice 14 (1.52bn).
-- Developer is not a column; names suggest 7 Azizi, 3 Binghatti projects.

-- Q5 check. Are project names split by inconsistent capitalisation?
-- (see query result: only "Imperial Residence" has 2 spellings, 25 rows,
-- so the Q5 ranking is unaffected; project names left as-is in the clean table)
SELECT UPPER(TRIM(project)) AS project_standardised,
       COUNT(DISTINCT project) AS spellings,
       COUNT(*) AS transactions,
       STRING_AGG(DISTINCT project, ' | ') AS spellings_found
FROM dld_sales_clean
WHERE project IS NOT NULL
GROUP BY UPPER(TRIM(project))
HAVING COUNT(DISTINCT project) > 1
ORDER BY transactions DESC
LIMIT 10;

-- Q6. Ready flats: cheapest areas per sq ft vs the Dubai-wide median
--     (areas with 300+ ready flat sales)
WITH city AS (
    SELECT PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY price_per_sqft)::numeric AS city_med
    FROM dld_sales_clean
    WHERE property_type = 'Flat' AND market_status = 'Ready'
)
SELECT area_name,
       COUNT(*) AS ready_flat_sales,
       ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY price_per_sqft)::numeric) AS median_ppsqft,
       ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY price_aed)::numeric) AS median_price_aed,
       ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY size_sqm)::numeric) AS median_size_sqm,
       ROUND(100.0 * (PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY price_per_sqft)::numeric
                      - city.city_med) / city.city_med) AS pct_vs_dubai_median
FROM dld_sales_clean
CROSS JOIN city
WHERE property_type = 'Flat' AND market_status = 'Ready'
GROUP BY area_name, city.city_med
HAVING COUNT(*) >= 300
ORDER BY median_ppsqft ASC
LIMIT 15;
-- Finding: among areas with 300+ ready flat sales, 10 of 15 are 25-54% below
-- the Dubai-wide ready-flat median (~AED 1,431/sqft). Cheapest: International
-- City Ph 1 (652/sqft, median AED 420k, n=925), Dubai Land Residence Complex
-- (851), International City Ph 2&3 (904), Discovery Gardens (931), Majan
-- (942). JVC is the deepest resale market (n=3,291) at 1,274/sqft (-11%).
-- Caveat: price per sqft only; building age, location, service charges and
-- rental yield are not in the data, so "lowest price" != "best value".



-- Q7. Month-over-month change in sales (window function)
WITH monthly AS (
    SELECT sale_month, COUNT(*) AS transactions
    FROM dld_sales_clean
    WHERE sale_month < DATE '2026-11-01'
    GROUP BY sale_month
)
SELECT sale_month,
       transactions,
       LAG(transactions) OVER (ORDER BY sale_month) AS previous_month,
       ROUND(100.0 * (transactions - LAG(transactions) OVER (ORDER BY sale_month))
             / LAG(transactions) OVER (ORDER BY sale_month), 1) AS pct_change_mom
FROM monthly
ORDER BY sale_month;
-- Finding: month-over-month change in clean sales. Largest drops: May -27.8%
-- (11,757 -> 8,493), Mar -17.5%, Aug -15.3%. Largest rise: Jun +35.6%
-- (8,493 -> 11,514); about half of that rebound (+1,447 of +3,021 sales)
-- came from Madinat Al Mataar off-plan sales (Q3b). Oct +2.2% is the first
-- increase after three monthly declines, driven by ready sales (+22%) while
-- off-plan fell 6%. One month does not establish a trend.