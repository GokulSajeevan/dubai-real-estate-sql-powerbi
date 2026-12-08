# Dubai Residential Sales 2026: SQL Analysis and Power BI Dashboard

An end-to-end analysis of **112,148 residential flat and villa sales** registered with the Dubai Land Department between 1 January and 3 November 2026. Raw data was loaded into PostgreSQL, audited and cleaned with documented rules, analysed with SQL, and presented in a four-page Power BI dashboard.

**Headline finding:** monthly sales fell by about a third between January and October 2026 (-34%), driven mostly by off-plan sales (-42%), while median price per sq ft stayed in a narrow range. Over the same period, buyers shifted toward smaller units.

![Market trend](dashboard/screenshots/page1_market_trend.png)

**[View the full dashboard as PDF (4 pages)](dashboard/dubai_real_estate_dashboard.pdf)**, no Power BI needed.

---

## Questions this project answers

1. How did sales volume, value and price per sq ft change month by month?
2. Which areas account for most sales, and how do off-plan and ready sales split?
3. How do off-plan and ready prices compare **within the same area**?
4. Did the mix of unit sizes change during the year?
5. Which projects sell the most?
6. Which areas have the lowest price per sq ft for ready flats?
7. How much did sales change from one month to the next?

## Data

- **Source:** Real Estate Transactions, Dubai Land Department, via [data.dubai](https://data.dubai/en/l/470061) and the [DLD open data portal](https://dubailand.gov.ae/en/open-data/real-estate-data/). Filters used: Transaction Type = Sales, 1 Jan 2026 to 3 Nov 2026.
- **Licence:** used under the [Dubai Open Data Licence](https://data.dubai/en/terms-conditions). The data embedded in the `.pbix` file remains under that licence. This is an independent analysis, not affiliated with or endorsed by Dubai Land Department or the Government of Dubai.
- **Size:** 135,987 rows, 22 columns (transaction date, area, project, property type, rooms, price, size, off-plan or ready, nearest metro/mall/landmark, and so on).
- The raw CSV is **not included** in this repository. See "How to reproduce" below.

## Data cleaning

Raw data was loaded as text into `dld_sales_raw` and left untouched. All cleaning happens in new tables, and every decision is documented in `sql/02_data_quality_checks.sql`.

| Stage | Rows | What happened |
|---|---|---|
| Raw | 135,987 | Imported as-is |
| In scope | 112,843 | Kept the three main sale procedures (about 97% of rows) and property subtypes Flat and Villa |
| After de-duplication | 112,820 | Removed 23 duplicate records of the same sale |
| **Clean** | **112,148** | Excluded 672 outliers (0.6%), stored in `dld_sales_excluded` with the reason |

Key decisions, each backed by a query:

- **Duplicates.** 25 transaction numbers appeared twice. The pairs were identical on every sale attribute and differed only in the nearest metro or mall column, so they were treated as the same sale recorded twice. Two of the 25 pairs were outside the analysis scope, which is why 23 rows were removed.
- **Scope.** The `usage = 'Residential'` label also contains offices, shops, hotel rooms and land, so it was not used. Scope was defined by property type and subtype instead.
- **Sale procedures.** Development registrations, lease-to-own and payment-plan records are priced 35-50% lower per sq m or are under 1% of rows each, so they were excluded.
- **Outliers.** Rows under AED 3,000 per sq m (603 rows, for example AED 163 for an 85 sq m flat) were removed. Rows under 25% of their own area's median (65 rows, areas with 30+ sales) were also removed, along with four extreme high-end errors (price per sq m of at least AED 100,000 and more than 8 times the area median, for example AED 920M for a 70 sq m flat). Four candidate rules were compared before choosing, and the other 53 very expensive sales were kept because they were consistent with their branded ultra-luxury projects.

## Key findings

![Key findings](dashboard/screenshots/page4_key_findings.png)

1. **Sales fell about a third.** Monthly sales dropped from 14,052 in January to 9,313 in October (-34%). Off-plan fell 42% (10,588 to 6,156) and ready fell 9% (3,464 to 3,157). The largest monthly drops were May (-27.8%), March (-17.5%) and August (-15.3%); June rebounded 35.6%, about half of it from a single launch zone (Madinat Al Mataar).
2. **Prices held steady.** Median price per sq ft stayed between about AED 1,390 and 1,530 for ready properties, and between about 1,710 and 1,790 for off-plan after an April peak of 1,928.
3. **Buyers moved to smaller units.** The median off-plan flat shrank from 76 sq m in January to 58 sq m in July, and recovered to 67 sq m in October. The shift was market-wide but amplified by Madinat Al Mataar, where the median flat fell from about 73 sq m to about 35 sq m from May.
4. **Off-plan carries a premium within the same area.** Among the 15 areas with the most flat sales (each with 100+ off-plan and 100+ ready flat sales), off-plan flats cost 23% to 76% more per sq ft than ready flats (median 41%), compared with only 24% for flats city-wide, likely because ready stock sits in pricier areas (not tested).
5. **The market is concentrated.** The 15 busiest areas account for 53% of sales. Madinat Al Mataar alone is 11% of sales and 99% off-plan, but it does not explain the overall decline: off-plan sales in all other areas fell 44% (9,924 in January to 5,526 in October).
6. **Lowest entry prices.** Among areas with 300+ ready flat sales, International City Phase 1 is cheapest at about AED 652 per sq ft, 54% below the Dubai-wide ready-flat median (AED 1,431). Jumeirah Village Circle is the deepest resale market, with 3,291 ready flat sales.

![Areas](dashboard/screenshots/page2_areas.png)
![What's selling](dashboard/screenshots/page3_whats_selling.png)

## Business implications and possible explanations

### What the data explains
- **Deal values fell faster than deal counts** (value -46%, count -34%, January to October) consistent with a shift toward smaller units: median price per sq ft moved only a few percent (off-plan 1,849 to 1,789, ready 1,493 to 1,410).
- **The off-plan slowdown was broad.** Off-plan sales fell 44% outside Madinat Al Mataar. That area's June-August launch wave masked part of the decline in the headline numbers.
- **City-wide averages understate the off-plan premium.** Within the same area, off-plan flats cost a median 41% more per sq ft than ready flats (23% to 76%), against 24% for flats city-wide, likely because ready stock sits in pricier areas.

### Possible explanations (not tested)
These are hypotheses. The dataset records registered sales only, so it cannot confirm any of them.
- **Launch timing.** Off-plan registrations depend on when developers release projects, and the June-August surge in Madinat Al Mataar looks launch-driven. *Test: project launch dates.*
- **Demand vs supply of small units.** The shift to studios and 1-beds could reflect buyers preferring lower ticket sizes, or developers launching more small units. *Test: compare the unit mix of launches with the unit mix of sales.*
- **Seasonality.** With one year of data, seasonal patterns cannot be separated from a trend. *Test: add 2025 data.*
- **Market conditions** (financing costs, sentiment, supply pipeline) are not in the data. *Test: bring in external series.*

### What this suggests for different readers
- **Developers and sales teams:** demand in recent launches skews to small units, and price per sq ft held steady, so smaller ticket sizes are consistent with a shift in unit mix. Unit mix is a lever to examine alongside price.
- **Buyers and investors:** compare off-plan and ready prices within the same area, not across the city. Low price per sq ft areas such as International City are cheapest per sq ft, but building age, service charges and rental yield are not in this data, so this is not evidence of better value.
- **Market analysts:** use medians and price per sq ft, not averages. Watch concentration, because one area (Madinat Al Mataar) made up 11% of all sales in this period.

### Next analyses
Rental yield by area (the DLD rents data sits beside the sales data), a year-on-year comparison with 2025, and project launch timing.

## Limitations

- The data records **what happened, not why**. Nothing here explains the decline in sales.
- Covers a single year (1 Jan to 3 Nov 2026), so there is no year-on-year comparison, and November has only three days of data (excluded from monthly charts).
- Off-plan prices are contract prices for unfinished units, usually on payment plans, so they are not directly comparable to ready prices. "Delayed Sell" records, which sit in the ready group, have off-plan-like prices.
- Price per sq ft is calculated from the registered area. Building age, exact location, service charges and rental yield are not in the data, so a low price per sq ft does not mean good value.
- There is no developer column. Project names suggest developers (for example Azizi and Binghatti) but this was not used as a field.
- Outlier rules are judgement calls. They remove 0.6% of rows, and all excluded rows are kept in `dld_sales_excluded` for review.

## Tools

- **PostgreSQL 18** and **pgAdmin 4:** loading, cleaning and analysis
- **SQL:** CTEs, window functions (`LAG`), `CREATE TABLE AS`, conditional aggregation with `FILTER`, `PERCENTILE_CONT` medians, `CASE`, joins, type casting, regular expressions, date functions, primary key checks
- **Power BI Desktop:** four-page dashboard, DAX measures, custom theme

## Repository structure

```
sql/
  01_create_and_import.sql      raw table and import notes
  02_data_quality_checks.sql    audit queries with findings and decisions
  03_cleaning.sql               builds the clean and excluded tables
  04_analysis.sql               seven business questions with findings
dashboard/
  dubai_real_estate_dashboard.pbix
  dubai_real_estate_dashboard.pdf   PDF export of all four pages
  screenshots/
README.md
```

## How to reproduce

1. Download sales transactions from the Dubai Land Department open data portal (Transactions tab, Transaction Type = Sales, 1 Jan to 3 Nov 2026).
2. Create a PostgreSQL database named `dubai_real_estate` and run `sql/01_create_and_import.sql`. Import the CSV into `dld_sales_raw`; all columns are stored as text on purpose, so bad values never block the load.
3. Run `sql/03_cleaning.sql` to build `dld_sales_clean` and `dld_sales_excluded`.
4. Run the queries in `sql/02_data_quality_checks.sql` and `sql/04_analysis.sql` to reproduce the findings.
5. Open the `.pbix` file and point it at your local `dld_sales_clean` table.

## About

**Gokul Sajeevan**, Data and Business Analyst based in Dubai. Master of Business Analytics (UTS), BSc Data Science.
[LinkedIn](https://www.linkedin.com/in/gokul-sajeevan-0b9494196) | [Portfolio](https://app.notion.com/p/Data-Analytics-Portfolio-Gokul-Sajeevan-2e7d8fd2309780a0bebaf738c896aae8?source=copy_link) | [Email](mailto:gokul.sajeevan@gmail.com)
