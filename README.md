# Electronics Retail Sales Analytics: PostgreSQL & Power BI

![PostgreSQL](https://img.shields.io/badge/PostgreSQL-336791?logo=postgresql&logoColor=white)
![SQL](https://img.shields.io/badge/SQL-Window%20Functions%20%7C%20CTEs-blue)
![Power BI](https://img.shields.io/badge/Power%20BI-F2C811?logo=powerbi&logoColor=black)
![DAX](https://img.shields.io/badge/DAX-Measures%20%7C%20RLS-orange)

An end-to-end analytics project on a multi-country electronics retailer: raw tables are audited and cleaned in PostgreSQL, modelled into a star schema, analysed against six business requirements in SQL, and presented in a 4-page Power BI dashboard with dynamic row-level security.

<!-- Add dashboard screenshots here once exported, e.g.:
![Executive Overview](images/executive_overview.png)
![Product & Pareto](images/product_pareto.png)
![Customer & RFM](images/customer_rfm.png)
![Store & Channel](images/store_channel.png)
-->

## Table of Contents

1. [Project Overview](#project-overview)
2. [Business Questions](#business-questions)
3. [Dataset](#dataset)
4. [Tech Stack](#tech-stack)
5. [Architecture & Workflow](#architecture--workflow)
6. [Data Quality & Cleaning](#data-quality--cleaning)
7. [Data Model](#data-model)
8. [Key Insights](#key-insights)
9. [Power BI Dashboard](#power-bi-dashboard)
10. [Getting Started](#getting-started)
11. [Repository Structure](#repository-structure)
12. [Skills Demonstrated](#skills-demonstrated)
13. [Assumptions & Notes](#assumptions--notes)
14. [AI Usage](#ai-usage)
15. [Author](#author)


## Project Overview

The retailer sells electronics through 66 physical stores and one online store across 8 countries. This project takes five raw source tables through a layered SQL pipeline (staging, clean, star schema), answers six business questions, and delivers the results as an interactive report.

**Headline results (full years 2016–2020):**

| Revenue | Gross Profit | Gross Margin | Orders | Avg. Order Value |
|:-:|:-:|:-:|:-:|:-:|
| $54.72M | $32.05M | 58.6% | 25,828 | ~$2,118 |

Revenue and profit are in USD, based on list price and unit cost. Orders are counted with `COUNT(DISTINCT order_number)`. Of the 15,266 customers, 11,887 placed at least one order (through 2021-02-20).

## Business Questions

| ID | Question | Main SQL techniques |
|---|---|---|
| BR-01 | How did monthly revenue, profit and orders trend from 2016 to 2020, and how large was the 2020 decline vs. 2019? | CTE, `LAG(…, 12)` for same-month YoY |
| BR-02 | Which categories and subcategories drive profit, and is it price or volume? | Aggregation, margin %, `CORR()` |
| BR-03 | Which products reach the annual Top 10 by profit, and how many stay there across years? | `DENSE_RANK()`, window `COUNT`, `STRING_AGG` |
| BR-04 | What share of products generates 80% of revenue? | Running `SUM` window, `ROW_NUMBER`, Pareto curve |
| BR-05 | How has the online share of orders and revenue changed, and did 2020 accelerate it? | Conditional `COUNT(DISTINCT …)`, `LAG` for percentage-point change |
| BR-06 | Which customers are high-value, loyal, at risk or lost? | RFM with `NTILE(5)` and `CASE` segmentation |

## Dataset

Source: Maven Analytics electronics retail dataset (sales, customers, products, stores and exchange-rate tables).

| Table | Rows | Content |
|---|--:|---|
| `sales` | 62,884 | Order lines (`order_number` + `line_item`), order and delivery dates, customer, store, product, quantity, currency |
| `customers` | 15,266 | Gender, birthday, city/state/zip/country/continent |
| `products` | 2,517 | Brand, colour, unit cost and price (USD), 32 subcategories, 8 categories |
| `stores` | 67 | 66 physical stores (country, state, square meters, open date) + the Online store (`store_key = 0`) |
| `exchange_rates` | 11,215 | Daily rates for 5 currencies (USD, CAD, AUD, GBP, EUR), 2015-01-01 to 2021-02-20 |

Orders span **2016-01-01 to 2021-02-20**. Jan–Feb 2021 is a partial period and is excluded from the full-year analysis (2016–2020).

## Tech Stack

- **PostgreSQL**: staging, auditing, cleaning, modelling, analysis (`project_1_final.sql`)
- **Power BI Desktop**: Power Query, data model, DAX, report design, row-level security (`Project_1.pbix`)

## Architecture & Workflow

```
raw_* (5 tables)  →  stg_* (working copies + audit)  →  clean_* (typed & constrained, "Silver")
                  →  Gold star schema (dim_* + fact_sales) + 2 views  →  Power BI (Power Query → DAX → report + RLS)
```

| Phase | What happens |
|---|---|
| 1. Staging & audit | Copy `raw_*` into `stg_*`; audit missing values, duplicates, whitespace, punctuation, spelling/casing, encoding, numeric/date ranges, key uniqueness and referential integrity |
| 2. Cleaning (Silver) | Build typed `clean_*` tables with primary keys, foreign keys and `CHECK` constraints; verify 1:1 row-count parity with staging |
| 3. Modelling (Gold) | Build 5 dimensions and `fact_sales` (62,884 rows, no fan-out), index the fact foreign keys, run `ANALYZE` |
| 4. Analysis | Six business requirements (BR-01 to BR-06), each followed by documented findings; two views feed Power BI |
| 5. Reporting | Power BI model, 24 DAX measures, 4 report pages, dynamic RLS |

## Data Quality & Cleaning

Audit results: **0** duplicate keys, **0** orphan foreign keys (store, product, customer, and currency + order date → exchange rate), **0** non-positive quantities, prices or rates, **0** orders delivered before they were placed. Row counts match 100% between `stg_*` and `clean_*`.

| Issue found | Handling |
|---|---|
| Prices stored as text with `$` and `,` (e.g. `$1,030.00`) | Stripped and cast to `NUMERIC(10,2)` |
| Dates stored as `M/D/YYYY` text | Parsed with `TO_DATE(..., 'MM/DD/YYYY')` |
| ALL-CAPS city names (3,885 rows) | `INITCAP` applied to `city`; names, products and states left unchanged because lowercase particles (van, de) and acronyms (TV, MP3) are valid |
| Zip codes with letters, spaces or leading zeros; Napoli's state code `NA` | Kept as `TEXT` so values are not mangled or read as NULL |
| 49,719 NULL delivery dates | Kept as valid: all are in-store purchases (`store_key ≠ 0`); online orders have none missing |
| NULL `square_meters` for the Online store | Kept as valid: no physical floor space; used to flag `store_channel = 'Online'` |
| Encoding corruption in 3 store state names (`Franche-ComtÃ©`, `La RÃ©union`, `Freistaat ThÃ¼ringen`) | Fixed in Power Query (Replace Values) |
| Stray `?` in customer name (`Ashley Dane?`) | Fixed in Power Query (Replace Values) |

Range checks: unit cost $0.48–$1,060.22, unit price $0.95–$3,199.99 (cost never exceeds price); quantity 1–10; birthdays 1935-02-03 to 2002-02-18; store area 245–2,105 sqm; exchange rates 0.6285–1.7253.

## Data Model

Pure star schema (no snowflaking) with one fact table at order-line grain.

```mermaid
erDiagram
    dim_customers ||--o{ fact_sales : customer_key
    dim_location  ||--o{ fact_sales : location_key
    dim_products  ||--o{ fact_sales : product_key
    dim_stores    ||--o{ fact_sales : store_key
    dim_date      ||--o{ fact_sales : "order_date (active)"
    dim_date      ||..o{ fact_sales : "delivery_date (inactive)"
    Security_Access }o--o{ dim_stores : "Country (RLS)"
```

| Table | Grain | Notes |
|---|---|---|
| `fact_sales` | 1 row per `order_number` + `line_item` (62,884) | Stores `unit_cost_usd`, `unit_price_usd`, `exchange_rate`, `revenue_usd`, `cost_usd`, `profit_usd`, `revenue_local`, `delivery_days` |
| `dim_customers` | 1 row per customer (15,266) | Name, gender, birthday, birth year; RFM fields merged in Power Query from `gold_customer_rfm` |
| `dim_location` | 1 row per distinct customer geography (10,604) | Surrogate `location_key`; city, state, zip, country, continent |
| `dim_products` | 1 row per product (2,517) | Brand, colour, subcategory, category; Pareto fields merged in Power Query from `gold_product_pareto` |
| `dim_stores` | 1 row per store (67) | Includes `store_channel` (Physical / Online) |
| `dim_date` | 1 row per day, 2016-01-01 to 2021-02-27 (1,885) | Year, quarter, month, day of week, `is_weekend` |

Calculations in `fact_sales`: `revenue_usd = quantity × unit_price_usd`, `profit_usd = quantity × (unit_price_usd − unit_cost_usd)`, `revenue_local = quantity × unit_price_usd × exchange_rate`.

**Views for Power BI:** `gold_customer_rfm` (RFM scores and segment per purchasing customer) and `gold_product_pareto` (cumulative revenue curve per product).

## Key Insights

### BR-01: Sales trend and the 2020 decline

| Year | Revenue | Gross Profit | Margin | Orders | Revenue YoY |
|---|--:|--:|--:|--:|--:|
| 2016 | $6.95M | $4.11M | 59.1% | 2,865 | n/a |
| 2017 | $7.42M | $4.34M | 58.4% | 3,280 | +6.8% |
| 2018 | $12.79M | $7.46M | 58.4% | 5,965 | +72.3% |
| 2019 | $18.26M | $10.70M | 58.6% | 9,083 | +42.8% |
| 2020 | $9.29M | $5.45M | 58.6% | 4,635 | −49.1% |

- **Strong seasonality:** revenue and orders peak in Dec–Feb (Dec 2019: $2.48M, 1,250 orders) and drop sharply in March–April (Apr 2019: $149.9K, 75 orders). Same-month YoY (`LAG(…, 12)`) removes this effect.
- **Growth to 2019:** every month of 2019 grew YoY (+16.08% to +112.23% revenue), peaking at +125.40% in Nov 2018. Annual gross margin stayed between 58.4% and 59.1%.
- **2020 decline:** Jan and Feb started positive (+6.60%, +5.92% revenue). Contraction began in March (−20.21%) and deepened from May (−44.93%) to November (−85.04%). Dec 2020 revenue was $651.5K vs. $2.48M in Dec 2019 (−73.70%). April's +45.20% is a low-base effect (80 vs. 75 orders).

### BR-02: Profit drivers by category

- **Computers** lead with $11.02M profit (43,169 units, $436.79 average selling price, 58.42% margin), then Home Appliances ($6.25M) and Cameras and camcorders ($3.84M). The top two categories deliver $17.27M, or 53.9% of total profit.
- **Games and Toys** rank last ($388.3K) despite 22,136 units sold, with a $32.06 average selling price and the lowest category margin (54.72%).
- **Desktops** are the #1 subcategory ($5.50M), more than 2× the #2 Televisions ($2.59M).
- Margins are similar across all 32 subcategories (53.65%–62.61%), so margin rate is not the main differentiator. Profit correlates moderately with both volume (r = 0.50) and price (r = 0.42): big-ticket items (Televisions, Water Heaters, Washers & Dryers) earn profit on modest volumes, while high-volume items (Movie DVD, Bluetooth Headphones) earn it through throughput.

### BR-03: Top 10 products by profit

- Only **23 of 2,517 products** ever reached an annual Top 10 (54 appearances, including ties). 14 of them (60.9%) repeated in two or more years.
- One product, **WWI Desktop PC2.33 X2330 Black**, was in the Top 10 every year (2016–2020, $333.1K combined).
- The Top 10 shifted from mostly Home Appliances and TV and Video in 2016 (one Computer SKU) to **all Computers in 2020** (nine desktop PCs plus a Proseware projector as #1 at $69,057.90).

### BR-04: Product revenue concentration (Pareto)

- **709 of 2,517 products (28.17%) generate 80% of revenue**, closer to an 80/28 split than a strict 80/20.
- The top 14 products (0.56% of the catalog) account for about 10% of revenue, and the top 225 (8.94%) for about 50%. The bottom 1,808 products (71.83%) generate about 20%.

### BR-05: Online channel shift

| Year | Online share of orders | Online share of revenue |
|---|--:|--:|
| 2016 | 16.61% | 16.83% |
| 2017 | 19.63% | 18.71% |
| 2018 | 20.87% | 20.19% |
| 2019 | 22.09% | 21.40% |
| 2020 | 23.11% | 22.27% |

- Online share rose every year (about +6.5 pp of orders and +5.4 pp of revenue from 2016 to 2020).
- **2020 did not accelerate the shift:** the 2019→2020 gain (+1.02 pp orders, +0.87 pp revenue) was the smallest annual step. In absolute terms online orders fell 46.6% (2,006 → 1,071) and online revenue fell 47.0% ($3.91M → $2.07M), so e-commerce did not offset the drop in physical stores.

### BR-06: Customer RFM segmentation

Snapshot date 2021-02-20. Recency and Monetary are scored 1–5 with `NTILE(5)`; Frequency uses tiers 1, 2, 3, 4 and 5+. The 3,379 customers with no orders are excluded, leaving 11,887 purchasing customers, and the segments reconcile to 100% of all-order revenue ($55.76M, orders through 2021-02-20).

| Segment | Customers | % of buyers | Revenue | % of revenue | Avg. orders | Avg. spend | Avg. days since last order |
|---|--:|--:|--:|--:|--:|--:|--:|
| Loyal Customers | 2,097 | 17.64% | $13.68M | 24.53% | 3.40 | $6,521.40 | 361 |
| Champions | 1,112 | 9.35% | $12.95M | 23.23% | 5.01 | $11,644.98 | 251 |
| At Risk | 1,620 | 13.63% | $12.33M | 22.12% | 2.26 | $7,613.79 | 925 |
| Hibernating / Lost | 4,685 | 39.41% | $9.12M | 16.35% | 1.34 | $1,945.86 | 871 |
| Potential Loyalists | 1,346 | 11.32% | $5.69M | 10.20% | 2.00 | $4,224.77 | 285 |
| New / Recent Customers | 1,027 | 8.64% | $1.99M | 3.58% | 1.00 | $1,941.25 | 290 |

- **Champions + Loyal Customers** are 27% of buyers but drive about 48% of revenue ($26.62M).
- **At Risk** customers are high-value past buyers ($7,613.79 average spend) inactive for 925 days on average, flagged in the SQL findings as the top priority for win-back campaigns.
- The dashboard's RFM chart is filtered to 2016–2020, so its segment revenue is slightly lower than the table above (which covers all orders through 2021-02-20).

## Power BI Dashboard

`Project_1.pbix` connects to the PostgreSQL gold layer (`localhost`, database `Project 1`) and applies report-level filters for years 2016–2020 and purchasing customers only.

| Page | Contents |
|---|---|
| **Executive Overview** | KPI cards (Revenue, Profit, Gross Margin %, Orders, AOV, Revenue YoY %, Online orders and share); year slicer; monthly revenue with YoY growth; online order volume and share by year |
| **Product & Pareto** | Total / active / top-80% product counts; category slicer; category revenue and gross margin %; product Pareto curve with an 80% target line |
| **Customer and RFM** | Total and purchasing customers, revenue per customer, active buyer rate; RFM segment headcount vs. revenue; customers and revenue by customer country |
| **Store and channel** | Physical store count, revenue, floor area and average revenue per store; physical vs. online revenue by customer country; store productivity scatter (floor area vs. revenue); country slicer |

Each page has a reset button (bookmark) that clears its filters.

**Data model and DAX:** 24 measures in a dedicated `_measure` table, for example:

```dax
Revenue PY             = CALCULATE([Total Revenue], SAMEPERIODLASTYEAR(dim_date[date_key]))
Revenue YOY %          = DIVIDE([Total Revenue] - [Revenue PY], [Revenue PY], BLANK())
Online Revenue Share % = DIVIDE([Online Revenue], [Total Revenue])
Pareto Top 80% count   = CALCULATE(COUNT(dim_products[cum_revenue_pct]), dim_products[cum_revenue_pct] <= 80)
```

**Power Query:** merges the two SQL views into `dim_customers` and `dim_products`, and fixes the encoding and name issues listed above.

**Row-level security:** the `Dynamic_Country_Access` role filters the `Security_Access` table with `[User Email] = USERPRINCIPALNAME()`. The table maps each user to one or more store countries plus the Online store and filters `dim_stores`, so each user sees sales made through the stores of their assigned countries and through the Online store.

## Getting Started

**Prerequisites:** PostgreSQL and Power BI Desktop.

1. Create a new, empty PostgreSQL database named `Project 1`.
2. Load the five source files into tables `raw_customers`, `raw_stores`, `raw_products`, `raw_exchange_rates` and `raw_sales`, with all columns as text (the script casts types during cleaning). The load step is not part of the script. Expected columns:

   <details>
   <summary>Raw table columns</summary>

   | Table | Columns |
   |---|---|
   | `raw_customers` | customer_key, gender, name, city, state_code, state, zip_code, country, continent, birthday |
   | `raw_stores` | store_key, country, state, square_meters, open_date |
   | `raw_products` | product_key, product_name, brand, color, unit_cost_usd, unit_price_usd, subcategory_key, subcategory, category_key, category |
   | `raw_exchange_rates` | rate_date, currency, exchange |
   | `raw_sales` | order_number, line_item, order_date, delivery_date, customer_key, store_key, product_key, quantity, currency_code |

   </details>
3. Run `project_1_final.sql` from top to bottom. It builds the `stg_*`, `clean_*` and gold tables, runs the BR-01 to BR-06 queries, and finishes by creating the two views (`gold_customer_rfm`, `gold_product_pareto`) that Power BI reads.
4. Open `Project_1.pbix`, update the data source to your server and database (**Transform data → Data source settings**), and refresh.
5. To test row-level security, use **Modeling → View as → Dynamic_Country_Access** and enter a user email from the `Security_Access` table.

## Repository Structure

```
├── project_1_final.sql   # Audit, cleaning, star schema, BR-01–BR-06 analysis, views
├── Project_1.pbix        # Power BI model and 4-page dashboard
└── README.md
```

## Skills Demonstrated

- **SQL (PostgreSQL):** CTEs, window functions (`LAG`, `NTILE`, `DENSE_RANK`, `ROW_NUMBER`, running totals), `CORR`, `PERCENTILE_CONT`, `FILTER`, `STRING_AGG`, regex checks, views, constraints, indexes
- **Data quality:** systematic audit across five tables with documented findings and decisions
- **Data modelling:** layered pipeline (staging → Silver → Gold), star schema, grain definition, fan-out check
- **Business analysis:** seasonality and YoY analysis, Pareto concentration, channel mix, RFM segmentation
- **Power BI:** Power Query merges, DAX measures and time intelligence, interactive report design, dynamic row-level security

## Assumptions & Notes

- Revenue and profit use list price and unit cost in USD. Exchange rates are applied only to `revenue_local`.
- Full-year analysis covers 2016–2020; Jan–Feb 2021 is partial and excluded from BR-01 to BR-03 and BR-05. BR-04 and BR-06 use all orders through 2021-02-20.
- The Pareto cutoff is 709 products in SQL (it includes the product that crosses the 80% line). The dashboard card counts products with cumulative revenue ≤ 80% and shows 708.
- The Online store (`store_key = 0`) is separated from physical stores (`store_key ≥ 1`) in channel analysis.

## AI Usage

Because this is a self-directed personal project without a live stakeholder, AI tools were used strictly in a supporting role:

- **Business requirements:** Used to brainstorm and frame the six business questions (`BR-01` to `BR-06`) to simulate real-world stakeholder requests.
- **SQL review:** Used to double-check SQL queries for edge cases, logic, and syntax accuracy after drafting them.

## Author

**Ritesh**

<!-- Add your LinkedIn / GitHub / email links here -->
