SELECT 'raw_customers' AS table_name, COUNT(*) AS row_count FROM raw_customers
UNION ALL
SELECT 'raw_stores', COUNT(*) FROM raw_stores
UNION ALL
SELECT 'raw_products', COUNT(*) FROM raw_products
UNION ALL
SELECT 'raw_exchange_rates', COUNT(*) FROM raw_exchange_rates
UNION ALL
SELECT 'raw_sales', COUNT(*) FROM raw_sales;

-- Verify Napoli state_code loaded as text 'NA' (DQ-03)
SELECT DISTINCT state_code 
FROM raw_customers 
WHERE city ILIKE 'napoli';

SELECT * FROM raw_customers LIMIT 10;
SELECT * FROM raw_stores LIMIT 10;
SELECT * FROM raw_products LIMIT 10;
SELECT * FROM raw_exchange_rates LIMIT 10;
SELECT * FROM raw_sales LIMIT 10;

-- create a working staging TABLE
DROP TABLE IF EXISTS stg_customers;
CREATE TABLE stg_customers AS
SELECT * FROM raw_customers;

DROP TABLE IF EXISTS stg_stores;
CREATE TABLE stg_stores AS
SELECT * FROM raw_stores;

DROP TABLE IF EXISTS stg_products;
CREATE TABLE stg_products AS
SELECT * FROM raw_products;

DROP TABLE IF EXISTS stg_exchange_rates;
CREATE TABLE stg_exchange_rates AS
SELECT * FROM raw_exchange_rates;

DROP TABLE IF EXISTS stg_sales;
CREATE TABLE stg_sales AS
SELECT * FROM raw_sales;

SELECT * FROM stg_customers LIMIT 10;
SELECT * FROM stg_stores LIMIT 10;
SELECT * FROM stg_products LIMIT 10;
SELECT * FROM stg_exchange_rates LIMIT 10;
SELECT * FROM stg_sales LIMIT 10;

-- =============================================================================
-- Macro Inspection & Data Type Mapping
-- =============================================================================
-- stg_customers:
--   * Cast customer_key to INT and birthday to DATE (MM/DD/YYYY).
--   * Keep zip_code and state_code as TEXT (4,230 UK/Canada/NL postcodes contain
--     letters/spaces, US zip codes have leading zeros, and Napoli uses 'NA').
--
-- stg_stores:
--   * Cast store_key and square_meters to INT (allowing NULL for StoreKey 0),
--     and open_date to DATE.
--
-- stg_products:
--   * Cast product_key, subcategory_key, and category_key to INT.
--   * Strip '$' and spaces from unit_cost_usd and unit_price_usd, then cast
--     to NUMERIC(10,2).
--
-- stg_exchange_rates:
--   * Cast rate_date to DATE, keep currency as TEXT ('USD', 'CAD', etc.),
--     and cast exchange to NUMERIC(10,4) to preserve full 4-decimal FX precision.
--
-- stg_sales:
--   * Cast order_number, line_item, customer_key, store_key, product_key, and
--     quantity to INT.
--   * Cast order_date and delivery_date to DATE (keeping NULL delivery_date for
--     in-store orders), and keep currency_code as TEXT.
-- =============================================================================

-- Missing value audit
-- 1. stg_exchange_rates
SELECT COUNT(*) AS missing_values
FROM stg_exchange_rates
WHERE rate_date IS NULL OR TRIM(rate_date) = ''
   OR currency  IS NULL OR TRIM(currency)  = ''
   OR exchange  IS NULL OR TRIM(exchange)  = '';
--2. stg_customers
SELECT COUNT(*) AS missing_values
FROM stg_customers
WHERE customer_key IS NULL OR TRIM(customer_key) = ''
   OR gender       IS NULL OR TRIM(gender)       = ''
   OR name         IS NULL OR TRIM(name)         = ''
   OR city         IS NULL OR TRIM(city)         = ''
   OR state_code   IS NULL OR TRIM(state_code)   = ''
   OR state        IS NULL OR TRIM(state)        = ''
   OR zip_code     IS NULL OR TRIM(zip_code)     = ''
   OR country      IS NULL OR TRIM(country)      = ''
   OR continent    IS NULL OR TRIM(continent)    = ''
   OR birthday     IS NULL OR TRIM(birthday)     = '';

-- 3. stg_products
SELECT COUNT(*) AS missing_values
FROM stg_products
WHERE product_key     IS NULL OR TRIM(product_key)     = ''
   OR product_name    IS NULL OR TRIM(product_name)    = ''
   OR brand           IS NULL OR TRIM(brand)           = ''
   OR color           IS NULL OR TRIM(color)           = ''
   OR unit_cost_usd   IS NULL OR TRIM(unit_cost_usd)   = ''
   OR unit_price_usd  IS NULL OR TRIM(unit_price_usd)  = ''
   OR subcategory_key IS NULL OR TRIM(subcategory_key) = ''
   OR subcategory     IS NULL OR TRIM(subcategory)     = ''
   OR category_key    IS NULL OR TRIM(category_key)    = ''
   OR category        IS NULL OR TRIM(category)        = '';

 -- 4. stg_sales 
 
SELECT COUNT(*) AS missing_values
FROM stg_sales
WHERE order_number  IS NULL OR TRIM(order_number)  = ''
   OR line_item     IS NULL OR TRIM(line_item)     = ''
   OR order_date    IS NULL OR TRIM(order_date)    = ''
   OR delivery_date IS NULL OR TRIM(delivery_date) = ''
   OR customer_key  IS NULL OR TRIM(customer_key)  = ''
   OR store_key     IS NULL OR TRIM(store_key)     = ''
   OR product_key   IS NULL OR TRIM(product_key)   = ''
   OR quantity      IS NULL OR TRIM(quantity)      = ''
   OR currency_code IS NULL OR TRIM(currency_code) = '';

-- Audit Note (stg_sales):
--   49,719 rows have NULL/blank delivery_date, occurring exclusively on in-store
--   purchases (store_key != '0') where customers take items at checkout without shipping.
--   Online orders (store_key = '0') have 0 missing delivery dates. Preserving NULLs as valid.


select * from stg_stores limit 10;
-- 5. stg_stores
SELECT COUNT(*) AS missing_values
FROM stg_stores
WHERE store_key     IS NULL OR TRIM(store_key)     = ''
   OR country       IS NULL OR TRIM(country)       = ''
   OR state         IS NULL OR TRIM(state)         = ''
   OR square_meters IS NULL OR TRIM(square_meters) = ''
   OR open_date     IS NULL OR TRIM(open_date)     = '';

-- Audit Note (stg_stores):
--   1 row has a NULL/blank value in square_meters, belonging exclusively to
--   store_key = '0' (the Online storefront, which has no physical floor space).
--   All 66 physical stores and all other columns have 0 missing values. Preserving NULL as valid.

-- Duplicate CHECK
-- 1. stg_exchange_rates
SELECT 
    TRIM(rate_date) AS rate_date,
    TRIM(currency)  AS currency,
    COUNT(*)        AS total_count
FROM stg_exchange_rates
GROUP BY 
    TRIM(rate_date), 
    TRIM(currency)
HAVING COUNT(*) > 1;
-- Audit Note (stg_exchange_rates): 0 duplicate keys found across (rate_date, currency).

--2. stg_customers

SELECT 
    TRIM(customer_key) AS customer_key,
    COUNT(*)           AS total_count
FROM stg_customers
GROUP BY TRIM(customer_key)
HAVING COUNT(*) > 1;
-- Audit Note (stg_customers): 0 duplicate keys found across (customer_key).

-- 3. stg_products
SELECT 
    TRIM(product_key) AS product_key,
    COUNT(*)          AS total_count
FROM stg_products
GROUP BY TRIM(product_key)
HAVING COUNT(*) > 1;

-- Audit Note (stg_products): 0 duplicate keys found across (product_key).


-- 4. stg_sales
SELECT 
    TRIM(order_number) AS order_number,
    TRIM(line_item)    AS line_item,
    COUNT(*)           AS total_count
FROM stg_sales
GROUP BY 
    TRIM(order_number), 
    TRIM(line_item)
HAVING COUNT(*) > 1;

-- Audit Note (stg_sales): 0 duplicate keys found across composite grain (order_number, line_item). 
-- order_number alone repeats for multi-item orders;

-- 5. stg_stores
SELECT 
    TRIM(store_key) AS store_key,
    COUNT(*)        AS total_counts
FROM stg_stores
GROUP BY TRIM(store_key)
HAVING COUNT(*) > 1;
-- Audit Note (stg_stores): 0 duplicate keys found across (store_key).

-- Category Consistency Check: 1. Invisible Leading/Trailing Spaces
-- Table: stg_exchange_rates (Column: currency)
SELECT 
    '[' || currency || ']' AS padded_currency,
    COUNT(*)               AS row_count
FROM stg_exchange_rates
WHERE currency <> TRIM(currency)
GROUP BY currency;
-- Audit Note (stg_exchange_rates.currency): 0 rows with leading/trailing whitespace.

-- Table: stg_customers

-- Category Consistency Check: 1. Invisible Leading/Trailing Spaces (stg_customers)
SELECT 'gender'     AS column_name, '[' || gender || ']'     AS padded_value, COUNT(*) AS row_count FROM stg_customers WHERE gender <> TRIM(gender)         GROUP BY gender
UNION ALL
SELECT 'name'       AS column_name, '[' || name || ']'       AS padded_value, COUNT(*) AS row_count FROM stg_customers WHERE name <> TRIM(name)             GROUP BY name
UNION ALL
SELECT 'city'       AS column_name, '[' || city || ']'       AS padded_value, COUNT(*) AS row_count FROM stg_customers WHERE city <> TRIM(city)             GROUP BY city
UNION ALL
SELECT 'state_code' AS column_name, '[' || state_code || ']' AS padded_value, COUNT(*) AS row_count FROM stg_customers WHERE state_code <> TRIM(state_code) GROUP BY state_code
UNION ALL
SELECT 'state'      AS column_name, '[' || state || ']'      AS padded_value, COUNT(*) AS row_count FROM stg_customers WHERE state <> TRIM(state)           GROUP BY state
UNION ALL
SELECT 'country'    AS column_name, '[' || country || ']'    AS padded_value, COUNT(*) AS row_count FROM stg_customers WHERE country <> TRIM(country)       GROUP BY country
UNION ALL
SELECT 'continent'  AS column_name, '[' || continent || ']'  AS padded_value, COUNT(*) AS row_count FROM stg_customers WHERE continent <> TRIM(continent)   GROUP BY continent;

-- Audit Note (stg_customers): 0 rows with leading/trailing whitespace across (gender, name, city, state_code, state, country, continent).

-- Table - stg_products
-- Category Consistency Check: 1. Invisible Leading/Trailing Spaces (stg_products)
SELECT 'product_name' AS column_name, '[' || product_name || ']' AS padded_value, COUNT(*) AS row_count FROM stg_products WHERE product_name <> TRIM(product_name) GROUP BY product_name
UNION ALL
SELECT 'brand'        AS column_name, '[' || brand || ']'        AS padded_value, COUNT(*) AS row_count FROM stg_products WHERE brand <> TRIM(brand)               GROUP BY brand
UNION ALL
SELECT 'color'        AS column_name, '[' || color || ']'        AS padded_value, COUNT(*) AS row_count FROM stg_products WHERE color <> TRIM(color)               GROUP BY color
UNION ALL
SELECT 'subcategory'  AS column_name, '[' || subcategory || ']'  AS padded_value, COUNT(*) AS row_count FROM stg_products WHERE subcategory <> TRIM(subcategory)   GROUP BY subcategory
UNION ALL
SELECT 'category'     AS column_name, '[' || category || ']'     AS padded_value, COUNT(*) AS row_count FROM stg_products WHERE category <> TRIM(category)         GROUP BY category; 
-- Audit Note (stg_products): 0 rows with leading/trailing whitespace across (product_name, brand, color, subcategory, category).

-- TABLE - stg_sales
-- Category Consistency Check: 1. Invisible Leading/Trailing Spaces (stg_sales)
SELECT 
    '[' || currency_code || ']' AS padded_currency_code,
    COUNT(*)                    AS row_count
FROM stg_sales
WHERE currency_code <> TRIM(currency_code)
GROUP BY currency_code;
-- Audit Note (stg_sales.currency_code): 0 rows with leading/trailing whitespace.

-- TABLE - stg_stores
-- Category Consistency Check: 1. Invisible Leading/Trailing Spaces (stg_stores)
SELECT 'country' AS column_name, '[' || country || ']' AS padded_value, COUNT(*) AS row_count FROM stg_stores WHERE country <> TRIM(country) GROUP BY country
UNION ALL
SELECT 'state'   AS column_name, '[' || state || ']'   AS padded_value, COUNT(*) AS row_count FROM stg_stores WHERE state <> TRIM(state)     GROUP BY state;
-- Audit Note (stg_stores): 0 rows with leading/trailing whitespace across (country, state).

-- Category Consistency Check: 2. Leading & Trailing Punctuation
-- Table: stg_exchange_rates (Column: currency)
SELECT 
    currency,
    COUNT(*) AS row_count
FROM stg_exchange_rates
WHERE currency ~ '^[^a-zA-Z0-9(]|[^a-zA-Z0-9)]$'
GROUP BY currency;
-- Audit Note (stg_exchange_rates.currency): 0 rows with leading/trailing punctuation.

--Table: stg_customers

-- Category Consistency Check: 2. Leading & Trailing Punctuation (Unicode-Aware)
SELECT 'gender'     AS column_name, gender     AS dirty_value, COUNT(*) AS row_count FROM stg_customers WHERE gender     ~ '^[^[:alpha:][:digit:](]|[^[:alpha:][:digit:])]$' GROUP BY gender
UNION ALL
SELECT 'name'       AS column_name, name       AS dirty_value, COUNT(*) AS row_count FROM stg_customers WHERE name       ~ '^[^[:alpha:][:digit:](]|[^[:alpha:][:digit:])]$' GROUP BY name
UNION ALL
SELECT 'city'       AS column_name, city       AS dirty_value, COUNT(*) AS row_count FROM stg_customers WHERE city       ~ '^[^[:alpha:][:digit:](]|[^[:alpha:][:digit:])]$' GROUP BY city
UNION ALL
SELECT 'state_code' AS column_name, state_code AS dirty_value, COUNT(*) AS row_count FROM stg_customers WHERE state_code ~ '^[^[:alpha:][:digit:](]|[^[:alpha:][:digit:])]$' GROUP BY state_code
UNION ALL
SELECT 'state'      AS column_name, state      AS dirty_value, COUNT(*) AS row_count FROM stg_customers WHERE state      ~ '^[^[:alpha:][:digit:](]|[^[:alpha:][:digit:])]$' GROUP BY state
UNION ALL
SELECT 'country'    AS column_name, country    AS dirty_value, COUNT(*) AS row_count FROM stg_customers WHERE country    ~ '^[^[:alpha:][:digit:](]|[^[:alpha:][:digit:])]$' GROUP BY country
UNION ALL
SELECT 'continent'  AS column_name, continent  AS dirty_value, COUNT(*) AS row_count FROM stg_customers WHERE continent  ~ '^[^[:alpha:][:digit:](]|[^[:alpha:][:digit:])]$' GROUP BY continent;

SELECT 
    customer_key,
    name,
    city,
    state,
    country
FROM stg_customers
WHERE name ~ '^[^[:alpha:][:digit:](]|[^[:alpha:][:digit:])]$'
   OR city ~ '^[^[:alpha:][:digit:](]|[^[:alpha:][:digit:])]$';

-- Audit Note (stg_customers): 2 rows flagged by leading/trailing punctuation regex:
--   1. customer_key = '32259', name = 'Ashley Dane?' -> TRUE DIRTY VALUE (strip trailing '?' in cleaning).
--   2. customer_key = '938993', city = 'CRAIGMYLE HO.' -> VALID UK ABBREVIATION ('Craigmyle House', Aberdeenshire); keep period, fix casing in Step 4.

-- Audit Note (stg_customers): 2 rows flagged by leading/trailing punctuation regex:
--   1. customer_key = '32259', name = 'Ashley Dane?' -> Resolved downstream in Power BI (Power Query Replace Values: 'Ashley Dane?' -> 'Ashley Dane').
--   2. customer_key = '938993', city = 'CRAIGMYLE HO.' -> VALID UK ABBREVIATION ('Craigmyle House', Aberdeenshire); keep period, fix casing in Step 4.


-- Category Consistency Check: 2. Leading & Trailing Punctuation (stg_products)
SELECT 'product_name' AS column_name, product_name AS dirty_value, COUNT(*) AS row_count FROM stg_products WHERE product_name ~ '^[^[:alpha:][:digit:](]|[^[:alpha:][:digit:])]$' GROUP BY product_name
UNION ALL
SELECT 'brand'        AS column_name, brand        AS dirty_value, COUNT(*) AS row_count FROM stg_products WHERE brand        ~ '^[^[:alpha:][:digit:](]|[^[:alpha:][:digit:])]$' GROUP BY brand
UNION ALL
SELECT 'color'        AS column_name, color        AS dirty_value, COUNT(*) AS row_count FROM stg_products WHERE color        ~ '^[^[:alpha:][:digit:](]|[^[:alpha:][:digit:])]$' GROUP BY color
UNION ALL
SELECT 'subcategory'  AS column_name, subcategory  AS dirty_value, COUNT(*) AS row_count FROM stg_products WHERE subcategory  ~ '^[^[:alpha:][:digit:](]|[^[:alpha:][:digit:])]$' GROUP BY subcategory
UNION ALL
SELECT 'category'     AS column_name, category     AS dirty_value, COUNT(*) AS row_count FROM stg_products WHERE category     ~ '^[^[:alpha:][:digit:](]|[^[:alpha:][:digit:])]$' GROUP BY category;
-- Audit Note (stg_products): 0 rows with leading/trailing punctuation across (product_name, brand, color, subcategory, category).

-- Table stg_sales

-- Category Consistency Check: 2. Leading & Trailing Punctuation (stg_sales)
SELECT 
    currency_code,
    COUNT(*) AS row_count
FROM stg_sales
WHERE currency_code ~ '^[^[:alpha:][:digit:](]|[^[:alpha:][:digit:])]$'
GROUP BY currency_code;
-- Audit Note (stg_sales.currency_code): 0 rows with leading/trailing punctuation.

-- Table - stg_stores
SELECT * from stg_stores limit 1;
-- Category Consistency Check: 2. Leading & Trailing Punctuation (stg_stores)
SELECT 'country' AS column_name, country AS dirty_value, COUNT(*) AS row_count FROM stg_stores WHERE country ~ '^[^[:alpha:][:digit:](]|[^[:alpha:][:digit:])]$' GROUP BY country
UNION ALL
SELECT 'state'   AS column_name, state   AS dirty_value, COUNT(*) AS row_count FROM stg_stores WHERE state ~ '^[^[:alpha:][:digit:](]|[^[:alpha:][:digit:])]$' GROUP BY state;

SELECT *
FROM stg_stores
WHERE state LIKE '%Ã%'
   OR country LIKE '%Ã%';
-- Audit Note (stg_stores): 3 rows with UTF-8/Latin-1 encoding corruption (mojibake) in state:
--   1. store_key = '14' (France): 'Franche-ComtÃ©' -> 'Franche-Comté' (flagged by trailing punctuation regex due to '©')
--   2. store_key = '15' (France): 'La RÃ©union' -> 'La Réunion'
--   3. store_key = '22' (Germany): 'Freistaat ThÃ¼ringen' -> 'Freistaat Thüringen'
--   Fix in cleaning via: CONVERT_FROM(CONVERT_TO(state, 'LATIN1'), 'UTF8')

-- Audit Note (stg_stores): 3 rows with UTF-8/Latin-1 encoding corruption (mojibake) in state:
--   1. store_key = '14' (France): 'Franche-ComtÃ©' -> 'Franche-Comté'
--   2. store_key = '15' (France): 'La RÃ©union' -> 'La Réunion'
--   3. store_key = '22' (Germany): 'Freistaat ThÃ¼ringen' -> 'Freistaat Thüringen'
-- Resolved downstream in Power BI (Power Query Replace Values) to maintain clean report labels.

-- Mojibake / Encoding Corruption Check (stg_customers)

SELECT 'name'  AS column_name, name  AS garbled_value, COUNT(*) AS row_count FROM stg_customers WHERE name  LIKE '%Ã%' OR name  LIKE '%©%' GROUP BY name
UNION ALL
SELECT 'city'  AS column_name, city  AS garbled_value, COUNT(*) AS row_count FROM stg_customers WHERE city  LIKE '%Ã%' OR city  LIKE '%©%' GROUP BY city
UNION ALL
SELECT 'state' AS column_name, state AS garbled_value, COUNT(*) AS row_count FROM stg_customers WHERE state LIKE '%Ã%' OR state LIKE '%©%' GROUP BY state;

-- Audit Note (stg_customers): 0 rows with UTF-8/Latin-1 mojibake ('Ã' / '©') across (name, city, state).

-- spelling drift or synonyms

-- Category Consistency Check: 3. Spelling Drift, Synonyms & Capitalization (stg_exchange_rates)
SELECT 
    currency,
    COUNT(*) AS row_count
FROM stg_exchange_rates
GROUP BY currency
ORDER BY currency;
-- Audit Note (stg_exchange_rates.currency): Clean — 5 distinct ISO codes (AUD, CAD, EUR, GBP, USD; 2,243 rows each), no spelling, synonym, or casing anomalies.

-- Table stg_customers
-- Category Consistency Check: 3. Spelling Drift, Synonyms & Capitalization (stg_customers)
SELECT 'gender'    AS column_name, gender    AS distinct_value, COUNT(*) AS row_count FROM stg_customers GROUP BY gender
UNION ALL
SELECT 'country'   AS column_name, country   AS distinct_value, COUNT(*) AS row_count FROM stg_customers GROUP BY country
UNION ALL
SELECT 'continent' AS column_name, continent AS distinct_value, COUNT(*) AS row_count FROM stg_customers GROUP BY continent
ORDER BY column_name, distinct_value;
-- Audit Note (stg_customers): Low-cardinality columns (continent, country, gender) are clean — 3 continents, 8 countries, 2 genders; no spelling, synonym, or casing drift.
-- Category Consistency Check: 3b. High-Cardinality Casing Collisions (stg_customers)
SELECT 
    'city'                           AS column_name,
    LOWER(city)                      AS normalized_value,
    COUNT(DISTINCT city)             AS variant_count,
    STRING_AGG(DISTINCT city, ' | ') AS variants,
    COUNT(*)                         AS total_rows
FROM stg_customers
GROUP BY LOWER(city)
HAVING COUNT(DISTINCT city) > 1
UNION ALL
SELECT 
    'state'                           AS column_name,
    LOWER(state)                      AS normalized_value,
    COUNT(DISTINCT state)             AS variant_count,
    STRING_AGG(DISTINCT state, ' | ') AS variants,
    COUNT(*)                          AS total_rows
FROM stg_customers
GROUP BY LOWER(state)
HAVING COUNT(DISTINCT state) > 1;
-- Audit Note (stg_customers): 0 case-collision duplicates across high-cardinality columns (city, state).

-- Table stg_products
SELECT 'color' AS column_name, color AS distinct_value, COUNT(*) AS total_count FROM stg_products GROUP BY color 
UNION ALL
SELECT 'brand' AS column_name, brand AS distinct_value, COUNT(*) AS total_count FROM stg_products GROUP BY brand 
UNION ALL
SELECT 'category' AS column_name, category AS distinct_value, COUNT(*) AS total_count FROM stg_products GROUP BY category 
UNION ALL
SELECT 'subcategory' AS column_name, subcategory AS distinct_value, COUNT(*) AS total_count FROM stg_products GROUP BY subcategory
ORDER BY column_name, distinct_value;
-- Audit Note (stg_products): Low-cardinality columns (brand, category, color, subcategory) are clean across all 67 distinct values — no spelling drift, synonyms, or casing anomalies. (product_name excluded here due to high cardinality; verify separately via LOWER() collision check).

-- Category Consistency Check: 3b. High-Cardinality Case-Collision Check (stg_products.product_name)
SELECT 
    LOWER(product_name)               AS normalized_value,
    COUNT(DISTINCT product_name)      AS variant_count,
    STRING_AGG(DISTINCT product_name, ' | ') AS variants,
    COUNT(*)                          AS row_count
FROM stg_products
GROUP BY LOWER(product_name)
HAVING COUNT(DISTINCT product_name) > 1;
-- Audit Note (stg_products.product_name): 0 case-collision duplicates found via LOWER(product_name) check.



-- Category Consistency Check: 3. Spelling Drift, Synonyms & Capitalization (stg_sales)
SELECT 
    currency_code,
    COUNT(*) AS row_count
FROM stg_sales
GROUP BY currency_code
ORDER BY currency_code;
-- Audit Note (stg_sales.currency_code): Clean — 5 distinct ISO codes (AUD, CAD, EUR, GBP, USD) matching stg_exchange_rates; no spelling, synonym, or casing anomalies.

-- Table - stg_customers
-- Capitalization Check: 4b. Intra-Table Title-Case Summary via CTE (stg_customers)
WITH casing_anomalies AS (
    SELECT 
        'name'   AS column_name,
        name     AS bad_value,
        CASE 
            WHEN name = UPPER(name) THEN 'ALL_CAPS'
            WHEN name = LOWER(name) THEN 'ALL_LOWER'
            ELSE 'LOWER_WORD_START'
        END      AS issue_type,
        COUNT(*) AS row_count
    FROM stg_customers
    WHERE name = LOWER(name) OR name = UPPER(name) OR name ~ '(^| )[a-z]'
    GROUP BY name

    UNION ALL

    SELECT 
        'city'   AS column_name,
        city     AS bad_value,
        CASE 
            WHEN city = UPPER(city) THEN 'ALL_CAPS'
            WHEN city = LOWER(city) THEN 'ALL_LOWER'
            ELSE 'LOWER_WORD_START'
        END      AS issue_type,
        COUNT(*) AS row_count
    FROM stg_customers
    WHERE city = LOWER(city) OR city = UPPER(city) OR city ~ '(^| )[a-z]'
    GROUP BY city

    UNION ALL

    SELECT 
        'state'  AS column_name,
        state    AS bad_value,
        CASE 
            WHEN state = UPPER(state) THEN 'ALL_CAPS'
            WHEN state = LOWER(state) THEN 'ALL_LOWER'
            ELSE 'LOWER_WORD_START'
        END      AS issue_type,
        COUNT(*) AS row_count
    FROM stg_customers
    WHERE state = LOWER(state) OR state = UPPER(state) OR state ~ '(^| )[a-z]'
    GROUP BY state

    UNION ALL

    SELECT 
        'country' AS column_name,
        country   AS bad_value,
        CASE 
            WHEN country = UPPER(country) THEN 'ALL_CAPS'
            WHEN country = LOWER(country) THEN 'ALL_LOWER'
            ELSE 'LOWER_WORD_START'
        END       AS issue_type,
        COUNT(*)  AS row_count
    FROM stg_customers
    WHERE country = LOWER(country) OR country = UPPER(country) OR country ~ '(^| )[a-z]'
    GROUP BY country
)
SELECT 
    column_name,
    issue_type,
    COUNT(*)       AS distinct_bad_values,
    SUM(row_count) AS affected_rows
FROM casing_anomalies
GROUP BY column_name, issue_type
ORDER BY column_name, issue_type;

-- Audit Note (stg_customers — Intra-Table Casing): Systemic ALL_CAPS inconsistency in city (3,377 distinct values across 3,885 rows; standardize with INITCAP during cleaning). LOWER_WORD_START flags in name (166), city (28), and state (17) reflect valid lowercase particles (e.g., van, de, on); country has 0 anomalies.

--stg_products
-- Capitalization Check: 4b. Intra-Table Title-Case Summary via CTE (stg_products)
WITH casing_anomalies AS (
    SELECT 
        'product_name' AS column_name, 
        product_name   AS bad_value,
        CASE
            WHEN product_name = UPPER(product_name) THEN 'ALL_CAPS'
            WHEN product_name = LOWER(product_name) THEN 'ALL_LOWER'
            ELSE 'LOWER_WORD_START'
        END            AS issue_type,
        COUNT(*)       AS row_count 
    FROM stg_products
    WHERE product_name = LOWER(product_name) 
       OR product_name = UPPER(product_name) 
       OR product_name ~ '(^| )[a-z]'
    GROUP BY product_name

    UNION ALL

    SELECT 
        'brand'  AS column_name, 
        brand    AS bad_value,
        CASE
            WHEN brand = UPPER(brand) THEN 'ALL_CAPS'
            WHEN brand = LOWER(brand) THEN 'ALL_LOWER'
            ELSE 'LOWER_WORD_START'
        END      AS issue_type,
        COUNT(*) AS row_count 
    FROM stg_products
    WHERE brand = LOWER(brand) 
       OR brand = UPPER(brand) 
       OR brand ~ '(^| )[a-z]'
    GROUP BY brand

    UNION ALL

    SELECT 
        'color'  AS column_name, 
        color    AS bad_value,
        CASE
            WHEN color = UPPER(color) THEN 'ALL_CAPS'
            WHEN color = LOWER(color) THEN 'ALL_LOWER'
            ELSE 'LOWER_WORD_START'
        END      AS issue_type,
        COUNT(*) AS row_count 
    FROM stg_products
    WHERE color = LOWER(color) 
       OR color = UPPER(color) 
       OR color ~ '(^| )[a-z]'
    GROUP BY color

    UNION ALL

    SELECT 
        'subcategory' AS column_name, 
        subcategory   AS bad_value,
        CASE
            WHEN subcategory = UPPER(subcategory) THEN 'ALL_CAPS'
            WHEN subcategory = LOWER(subcategory) THEN 'ALL_LOWER'
            ELSE 'LOWER_WORD_START'
        END           AS issue_type,
        COUNT(*)      AS row_count 
    FROM stg_products
    WHERE subcategory = LOWER(subcategory) 
       OR subcategory = UPPER(subcategory) 
       OR subcategory ~ '(^| )[a-z]'
    GROUP BY subcategory

    UNION ALL

    SELECT 
        'category' AS column_name, 
        category   AS bad_value,
        CASE
            WHEN category = UPPER(category) THEN 'ALL_CAPS'
            WHEN category = LOWER(category) THEN 'ALL_LOWER'
            ELSE 'LOWER_WORD_START'
        END        AS issue_type,
        COUNT(*)   AS row_count 
    FROM stg_products
    WHERE category = LOWER(category) 
       OR category = UPPER(category) 
       OR category ~ '(^| )[a-z]'
    GROUP BY category
)
SELECT 
    column_name,
    issue_type,
    COUNT(*)       AS distinct_bad_values,
    SUM(row_count) AS affected_rows
FROM casing_anomalies
GROUP BY column_name, issue_type
ORDER BY column_name, issue_type;
-- Audit Note (stg_products — Intra-Table Casing): Brand and color have 0 casing anomalies. Flags reflect domain-valid conventions rather than systemic errors: subcategory ALL_CAPS (2 distinct values across 71 rows, e.g., acronyms like TV/MP3) and LOWER_WORD_START in category (5 values, 1,135 rows), subcategory (2 values, 131 rows), and product_name (423 values, 423 rows) due to lowercase connectors/units (e.g., and, for, with). Do not apply blind INITCAP() during cleaning.



-- Table - stg_stores
-- Capitalization Check: 4b. Intra-Table Title-Case Summary via CTE (stg_stores)

WITH casing_anomalies AS (
    SELECT 
        'country' AS column_name, 
         country  AS bad_value,
        CASE
            WHEN country = UPPER(country) THEN 'ALL_CAPS'
            WHEN country = LOWER(country) THEN 'ALL_LOWER'
            ELSE 'LOWER_WORD_START'
        END            AS issue_type,
        COUNT(*)       AS row_count 
    FROM stg_stores
    WHERE country = LOWER(country) 
       OR country = UPPER(country) 
       OR country ~ '(^| )[a-z]'
    GROUP BY country

    UNION ALL

    SELECT 
        'state'  AS column_name, 
        state    AS bad_value,
        CASE
            WHEN state = UPPER(state) THEN 'ALL_CAPS'
            WHEN state = LOWER(state) THEN 'ALL_LOWER'
            ELSE 'LOWER_WORD_START'
        END      AS issue_type,
        COUNT(*) AS row_count 
    FROM stg_stores
    WHERE state = LOWER(state) 
       Or state = UPPER(state) 
       OR state ~ '(^| )[a-z]'
    GROUP BY state
	)
SELECT 
    column_name,
    issue_type,
    COUNT(*)       AS distinct_bad_values,
    SUM(row_count) AS affected_rows
FROM casing_anomalies
GROUP BY column_name, issue_type
ORDER BY column_name, issue_type;
-- Audit Note (stg_stores — Intra-Table Casing): country has 0 casing anomalies; state has 0 ALL_CAPS/ALL_LOWER anomalies and only 2 LOWER_WORD_START flags (2 distinct values, 2 rows) reflecting valid lowercase particles in state/region names. Capitalization audit complete across all 5 staging tables; only stg_customers.city requires INITCAP() standardization during cleaning.

-- Table - stg_exchange_rates
-- Capitalization Check: 4b. Intra-Table Casing Format (stg_exchange_rates)
SELECT 
    currency,
    COUNT(*) AS row_count
FROM stg_exchange_rates
WHERE currency <> UPPER(currency)
GROUP BY currency
ORDER BY currency;
-- Audit Note (stg_exchange_rates — Intra-Table Casing): Clean — 0 rows returned; all currency codes are consistently uppercase ISO strings.

-- ============================================================================
-- SECTION 5: NUMERIC & DATE RANGE CHECKS
-- ============================================================================
-- Table - stg_products
-- Numeric Cast-Safety Check: 5a. Raw Format Validation (stg_products.unit_price_usd)

 SELECT unit_price_usd, COUNT(*)
FROM stg_products
WHERE unit_price_usd IS NOT NULL
  AND TRIM(unit_price_usd) !~ '^-?[0-9]+(\.[0-9]+)?$'
GROUP BY unit_price_usd;
-- Audit Note (stg_products.unit_price_usd — Raw Format): 426 distinct price strings flagged due to currency formatting ('$' prefix and ',' thousands separator, e.g., '$1,030.00').

-- Numeric Cast-Safety Check: 5a. Stripped Format Validation (stg_products — unit_price_usd & unit_cost_usd)
SELECT 'unit_price_usd' AS col, unit_price_usd AS raw_val, COUNT(*)
FROM stg_products
WHERE unit_price_usd IS NOT NULL
  AND TRIM(REPLACE(REPLACE(unit_price_usd, '$', ''), ',', '')) !~ '^-?[0-9]+(\.[0-9]+)?$'
GROUP BY unit_price_usd

UNION ALL

SELECT 'unit_cost_usd' AS col, unit_cost_usd AS raw_val, COUNT(*)
FROM stg_products
WHERE unit_cost_usd IS NOT NULL
  AND TRIM(REPLACE(REPLACE(unit_cost_usd, '$', ''), ',', '')) !~ '^-?[0-9]+(\.[0-9]+)?$'
GROUP BY unit_cost_usd;
-- Audit Note (stg_products — Numeric Cast-Safety): Clean — 0 rows returned after stripping '$' and ','; all non-null values in unit_price_usd and unit_cost_usd can safely cast to NUMERIC during cleaning.

-- Numeric Range & Logic Check: 5b. Boundary, Distribution & Margin Validation (stg_products)
WITH parsed_products AS (
    SELECT 
        TRIM(REPLACE(REPLACE(unit_cost_usd, '$', ''), ',', ''))::NUMERIC  AS cost_usd,
        TRIM(REPLACE(REPLACE(unit_price_usd, '$', ''), ',', ''))::NUMERIC AS price_usd
    FROM stg_products
)
SELECT 
    MIN(cost_usd)                                                     AS min_cost_usd,
    ROUND(AVG(cost_usd), 2)                                           AS avg_cost_usd,
    PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY cost_usd)::NUMERIC    AS median_cost_usd,
    MAX(cost_usd)                                                     AS max_cost_usd,
    MIN(price_usd)                                                    AS min_price_usd,
    ROUND(AVG(price_usd), 2)                                          AS avg_price_usd,
    PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY price_usd)::NUMERIC   AS median_price_usd,
    MAX(price_usd)                                                    AS max_price_usd,
    COUNT(*) FILTER (WHERE cost_usd <= 0)                             AS non_positive_cost_rows,
    COUNT(*) FILTER (WHERE price_usd <= 0)                            AS non_positive_price_rows,
    COUNT(*) FILTER (WHERE cost_usd > price_usd)                      AS cost_exceeds_price_rows
FROM parsed_products;

-- Audit Note (stg_products — Numeric Range & Margin): Clean — unit_cost_usd ranges $0.48 to $1,060.22 (avg $147.66, median $86.67) and unit_price_usd ranges $0.95 to $3,199.99 (avg $356.83, median $199.99). Expected right-skew for electronics; 0 rows with non-positive values (<= 0) and 0 rows where cost exceeds price.

-- Table - stg_customers
-- Date Cast-Safety Check: 5a. Format Validation (stg_customers.birthday)
SELECT birthday, COUNT(*)
FROM stg_customers
WHERE birthday IS NOT NULL
  AND TRIM(birthday) !~ '^\d{1,2}/\d{1,2}/\d{4}$'
GROUP BY birthday;
-- Audit Note (stg_customers.birthday — Date Cast-Safety): Clean — 0 rows returned; all non-null values match M/D/YYYY format and can safely parse with TO_DATE(..., 'MM/DD/YYYY') during cleaning.

-- Date Range Check: 5b. Boundary & Outlier Validation (stg_customers.birthday)
WITH parsed_birthdays AS (
    SELECT TO_DATE(TRIM(birthday), 'MM/DD/YYYY') AS bday
    FROM stg_customers
    WHERE birthday IS NOT NULL
)
SELECT 
    MIN(bday)                                                                   AS min_birthday,
    PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY EXTRACT(YEAR FROM bday))::INT   AS median_birth_year,
    MAX(bday)                                                                   AS max_birthday,
    COUNT(*) FILTER (WHERE bday > CURRENT_DATE)                                 AS future_dates,
    COUNT(*) FILTER (WHERE bday < DATE '1900-01-01')                            AS pre_1900_dates
FROM parsed_birthdays;
-- Audit Note (stg_customers.birthday — Date Format & Range): Clean — all non-null strings parse cleanly with TO_DATE(..., 'MM/DD/YYYY'); birthdays range from 1935-02-03 to 2002-02-18 (median birth year 1968), with 0 future dates and 0 pre-1900 dates.

-- Table - stg_stores
-- Numeric & Date Cast-Safety Check: 5a. Format Validation (stg_stores)
SELECT 'square_meters' AS col, square_meters AS bad_value, COUNT(*)
FROM stg_stores
WHERE square_meters IS NOT NULL
  AND TRIM(square_meters) !~ '^-?[0-9]+(\.[0-9]+)?$'
GROUP BY square_meters

UNION ALL

SELECT 'open_date' AS col, open_date AS bad_value, COUNT(*)
FROM stg_stores
WHERE open_date IS NOT NULL
  AND TRIM(open_date) !~ '^\d{1,2}/\d{1,2}/\d{4}$'
GROUP BY open_date;
-- Audit Note (stg_stores — Numeric & Date Cast-Safety): Clean — 0 rows returned; square_meters casts safely to NUMERIC and open_date matches M/D/YYYY format for TO_DATE(..., 'MM/DD/YYYY') during cleaning.
-- Numeric & Date Range Check: 5b. Boundary & Distribution Validation (stg_stores)
WITH parsed_stores AS (
    SELECT 
        TRIM(square_meters)::NUMERIC             AS sqm,
        TO_DATE(TRIM(open_date), 'MM/DD/YYYY')   AS open_dt
    FROM stg_stores
)
SELECT 
    MIN(sqm)                                                   AS min_sqm,
    ROUND(AVG(sqm), 2)                                         AS avg_sqm,
    PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY sqm)::NUMERIC  AS median_sqm,
    MAX(sqm)                                                   AS max_sqm,
    COUNT(*) FILTER (WHERE sqm <= 0)                           AS non_positive_sqm,
    MIN(open_dt)                                               AS min_open_date,
    MAX(open_dt)                                               AS max_open_date,
    COUNT(*) FILTER (WHERE open_dt > CURRENT_DATE)             AS future_open_dates
FROM parsed_stores;
-- Audit Note (stg_stores — Numeric & Date Range): Clean — square_meters ranges from 245 to 2,105 (avg 1,402.20, median 1,347.5) with 0 non-positive rows; open_date ranges from 2005-03-04 to 2019-03-05 with 0 future dates.


-- Table - stg_exchange_rates
-- Numeric & Date Cast-Safety Check: 5a. Format Validation (stg_exchange_rates)
SELECT 'exchange' AS col, exchange AS bad_value, COUNT(*)
FROM stg_exchange_rates
WHERE exchange IS NOT NULL
  AND TRIM(exchange) !~ '^-?[0-9]+(\.[0-9]+)?$'
GROUP BY exchange

UNION ALL

SELECT 'rate_date' AS col, rate_date AS bad_value, COUNT(*)
FROM stg_exchange_rates
WHERE rate_date IS NOT NULL
  AND TRIM(rate_date) !~ '^\d{1,2}/\d{1,2}/\d{4}$'
GROUP BY rate_date;
-- Audit Note (stg_exchange_rates — Numeric & Date Cast-Safety): Clean — 0 rows returned; exchange casts safely to NUMERIC and rate_date matches M/D/YYYY format for TO_DATE(..., 'MM/DD/YYYY') during cleaning.

-- Numeric & Date Range Check: 5b. Boundary & Distribution Validation (stg_exchange_rates)
WITH parsed_rates AS (
    SELECT 
        TO_DATE(TRIM(rate_date), 'MM/DD/YYYY') AS rt_date,
        TRIM(exchange)::NUMERIC                 AS rate
    FROM stg_exchange_rates
)
SELECT 
    MIN(rate)                                                   AS min_exchange_rate,
    ROUND(AVG(rate), 4)                                         AS avg_exchange_rate,
    PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY rate)::NUMERIC  AS median_exchange_rate,
    MAX(rate)                                                   AS max_exchange_rate,
    COUNT(*) FILTER (WHERE rate <= 0)                           AS non_positive_rates,
    MIN(rt_date)                                                AS min_rate_date,
    MAX(rt_date)                                                AS max_rate_date,
    COUNT(*) FILTER (WHERE rt_date > CURRENT_DATE)              AS future_rate_dates
FROM parsed_rates;
-- Audit Note (stg_exchange_rates — Numeric & Date Range): Clean — exchange ranges from 0.6285 to 1.7253 (avg 1.0617, median 1) with 0 non-positive rates; rate_date spans 2015-01-01 to 2021-02-20 with 0 future dates.

-- Table - stg_sales
-- Numeric & Date Cast-Safety Check: 5a. Format Validation (stg_sales)
SELECT 'quantity' AS col, quantity AS bad_value, COUNT(*)
FROM stg_sales
WHERE quantity IS NOT NULL
  AND TRIM(quantity) !~ '^-?[0-9]+$'
GROUP BY quantity

UNION ALL

SELECT 'line_item' AS col, line_item AS bad_value, COUNT(*)
FROM stg_sales
WHERE line_item IS NOT NULL
  AND TRIM(line_item) !~ '^-?[0-9]+$'
GROUP BY line_item

UNION ALL

SELECT 'order_date' AS col, order_date AS bad_value, COUNT(*)
FROM stg_sales
WHERE order_date IS NOT NULL
  AND TRIM(order_date) !~ '^\d{1,2}/\d{1,2}/\d{4}$'
GROUP BY order_date

UNION ALL

SELECT 'delivery_date' AS col, delivery_date AS bad_value, COUNT(*)
FROM stg_sales
WHERE delivery_date IS NOT NULL
  AND TRIM(delivery_date) !~ '^\d{1,2}/\d{1,2}/\d{4}$'
GROUP BY delivery_date;
-- Audit Note (stg_sales — Numeric & Date Cast-Safety): Clean — 0 rows returned; quantity and line_item cast safely to INT, and non-null order_date and delivery_date values match M/D/YYYY format for TO_DATE(..., 'MM/DD/YYYY') during cleaning.

-- Numeric & Date Range Check: 5b. Boundary, Distribution & Logic Validation (stg_sales)
WITH parsed_sales AS (
    SELECT 
        TRIM(quantity)::INT                          AS qty,
        TRIM(line_item)::INT                         AS line_num,
        TO_DATE(TRIM(order_date), 'MM/DD/YYYY')      AS ord_dt,
        TO_DATE(TRIM(delivery_date), 'MM/DD/YYYY')   AS del_dt
    FROM stg_sales
)
SELECT 
    MIN(qty)                                                     AS min_quantity,
    ROUND(AVG(qty), 2)                                           AS avg_quantity,
    PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY qty)::NUMERIC    AS median_quantity,
    MAX(qty)                                                     AS max_quantity,
    COUNT(*) FILTER (WHERE qty <= 0)                             AS non_positive_qty,
    MIN(line_num)                                                AS min_line_item,
    MAX(line_num)                                                AS max_line_item,
    COUNT(*) FILTER (WHERE line_num <= 0)                        AS non_positive_line_item,
    MIN(ord_dt)                                                  AS min_order_date,
    MAX(ord_dt)                                                  AS max_order_date,
    MIN(del_dt)                                                  AS min_delivery_date,
    MAX(del_dt)                                                  AS max_delivery_date,
    COUNT(*) FILTER (WHERE del_dt < ord_dt)                      AS delivered_before_order,
    COUNT(*) FILTER (WHERE ord_dt > CURRENT_DATE)                AS future_order_dates
FROM parsed_sales;

-- Audit Note (stg_sales — Numeric, Date & Shipping Logic): Clean — quantity ranges from 1 to 10 (avg 3.14, median 2) and line_item ranges from 1 to 7 with 0 non-positive rows; order_date spans 2016-01-01 to 2021-02-20 (within the exchange rate window), delivery_date spans 2016-01-06 to 2021-02-27, with 0 delivered_before_order rows and 0 future_order_dates.

-- ============================================================================
-- SECTION 6: PRIMARY KEY & REFERENTIAL INTEGRITY CHECKS
-- ============================================================================
-- Key Uniqueness Check: 6a. Primary Key Null & Duplicate Validation (All Tables)
SELECT 
    'stg_customers (customer_key)' AS table_key,
    COUNT(*)                       AS total_rows,
    COUNT(DISTINCT TRIM(customer_key)) AS distinct_keys,
    COUNT(*) - COUNT(DISTINCT TRIM(customer_key)) AS duplicate_or_null_rows
FROM stg_customers

UNION ALL

SELECT 
    'stg_products (product_key)',
    COUNT(*),
    COUNT(DISTINCT TRIM(product_key)),
    COUNT(*) - COUNT(DISTINCT TRIM(product_key))
FROM stg_products

UNION ALL

SELECT 
    'stg_stores (store_key)',
    COUNT(*),
    COUNT(DISTINCT TRIM(store_key)),
    COUNT(*) - COUNT(DISTINCT TRIM(store_key))
FROM stg_stores

UNION ALL

SELECT 
    'stg_exchange_rates (currency + rate_date)',
    COUNT(*),
    COUNT(DISTINCT (TRIM(currency), TO_DATE(TRIM(rate_date), 'MM/DD/YYYY'))),
    COUNT(*) - COUNT(DISTINCT (TRIM(currency), TO_DATE(TRIM(rate_date), 'MM/DD/YYYY')))
FROM stg_exchange_rates

UNION ALL

SELECT 
    'stg_sales (order_number + line_item)',
    COUNT(*),
    COUNT(DISTINCT (TRIM(order_number), TRIM(line_item))),
    COUNT(*) - COUNT(DISTINCT (TRIM(order_number), TRIM(line_item)))
FROM stg_sales;
-- Audit Note (All Tables — Primary Key Uniqueness & Nulls): Clean — 0 duplicate or null keys across all five staging tables: stg_stores (67), stg_products (2,517), stg_exchange_rates (11,215 on currency + rate_date), stg_customers (15,266), and stg_sales (62,884 on order_number + line_item).

-- Referential Integrity Check: 6b. Orphan Foreign Key Validation (stg_sales -> Dimensions)
SELECT 'customer_key' AS fk_column, COUNT(*) AS orphan_rows
FROM stg_sales s
LEFT JOIN stg_customers c
  ON TRIM(s.customer_key) = TRIM(c.customer_key)
WHERE c.customer_key IS NULL

UNION ALL

SELECT 'product_key', COUNT(*)
FROM stg_sales s
LEFT JOIN stg_products p
  ON TRIM(s.product_key) = TRIM(p.product_key)
WHERE p.product_key IS NULL

UNION ALL

SELECT 'store_key', COUNT(*)
FROM stg_sales s
LEFT JOIN stg_stores st
  ON TRIM(s.store_key) = TRIM(st.store_key)
WHERE st.store_key IS NULL

UNION ALL

SELECT 'currency_code + order_date -> exchange_rates', COUNT(*)
FROM stg_sales s
LEFT JOIN stg_exchange_rates er
  ON UPPER(TRIM(s.currency_code)) = UPPER(TRIM(er.currency))
 AND TO_DATE(TRIM(s.order_date), 'MM/DD/YYYY') = TO_DATE(TRIM(er.rate_date), 'MM/DD/YYYY')
WHERE er.exchange IS NULL;

-- Audit Note (stg_sales -> Dimensions — Referential Integrity): Clean — 0 orphan rows across all four foreign key relationships (store_key, product_key, customer_key, and currency_code + order_date -> stg_exchange_rates); safe to enforce PRIMARY KEY and FOREIGN KEY constraints in the clean layer.


-- ============================================================================
-- PHASE 2: DATA CLEANING (SILVER LAYER — TYPED & CONSTRAINED CLEAN_* TABLES)
-- ============================================================================
-- Step 1: Verify exact column list and ordinal order across all stg_* tables
SELECT 
    table_name,
    STRING_AGG(column_name, ', ' ORDER BY ordinal_position) AS columns
FROM information_schema.columns
WHERE table_schema = 'public'
  AND table_name LIKE 'stg_%'
GROUP BY table_name
ORDER BY table_name;

-- ============================================================================
-- Step 2: Build Typed & Constrained Clean Tables (Silver Layer)
-- ============================================================================
-- Drop in reverse dependency order so re-runs are idempotent

DROP TABLE IF EXISTS clean_sales;
DROP TABLE IF EXISTS clean_customers;
DROP TABLE IF EXISTS clean_products;
DROP TABLE IF EXISTS clean_stores;
DROP TABLE IF EXISTS clean_exchange_rates;

-- 1. clean_customers
CREATE TABLE clean_customers (
    customer_key    INT PRIMARY KEY,
    gender          TEXT,
    name            TEXT NOT NULL,
    city            TEXT,
    state_code      TEXT,
    state           TEXT,
    zip_code        TEXT,
    country         TEXT,
    continent       TEXT,
    birthday        DATE CHECK (birthday >= DATE '1900-01-01' AND birthday <= CURRENT_DATE)
);

INSERT INTO clean_customers (
    customer_key, gender, name, city, state_code, state, zip_code, country, continent, birthday
)
SELECT 
    TRIM(customer_key)::INT,
    INITCAP(TRIM(gender)),
    TRIM(name),
    INITCAP(TRIM(city)),
    UPPER(TRIM(state_code)),
    TRIM(state),
    TRIM(zip_code),
    TRIM(country),
    TRIM(continent),
    TO_DATE(TRIM(birthday), 'MM/DD/YYYY')
FROM stg_customers;

-- 2. clean_products
CREATE TABLE clean_products (
    product_key     INT PRIMARY KEY,
    product_name    TEXT NOT NULL,
    brand           TEXT,
    color           TEXT,
    unit_cost_usd   NUMERIC(10, 2) NOT NULL CHECK (unit_cost_usd > 0),
    unit_price_usd  NUMERIC(10, 2) NOT NULL CHECK (unit_price_usd >= unit_cost_usd),
    subcategory_key INT,
    subcategory     TEXT,
    category_key    INT,
    category        TEXT
);

INSERT INTO clean_products (
    product_key, product_name, brand, color, unit_cost_usd, unit_price_usd,
    subcategory_key, subcategory, category_key, category
)
SELECT 
    TRIM(product_key)::INT,
    TRIM(product_name),
    TRIM(brand),
    TRIM(color),
    TRIM(REPLACE(REPLACE(unit_cost_usd, '$', ''), ',', ''))::NUMERIC(10, 2),
    TRIM(REPLACE(REPLACE(unit_price_usd, '$', ''), ',', ''))::NUMERIC(10, 2),
    TRIM(subcategory_key)::INT,
    TRIM(subcategory),
    TRIM(category_key)::INT,
    TRIM(category)
FROM stg_products;

-- 3. clean_stores
CREATE TABLE clean_stores (
    store_key       INT PRIMARY KEY,
    country         TEXT NOT NULL,
    state           TEXT,
    square_meters   NUMERIC(10, 2) CHECK (square_meters > 0),
    open_date       DATE NOT NULL CHECK (open_date <= CURRENT_DATE)
);

INSERT INTO clean_stores (
    store_key, country, state, square_meters, open_date
)
SELECT 
    TRIM(store_key)::INT,
    TRIM(country),
    TRIM(state),
    NULLIF(TRIM(square_meters), '')::NUMERIC(10, 2),
    TO_DATE(TRIM(open_date), 'MM/DD/YYYY')
FROM stg_stores;

-- 4. clean_exchange_rates
CREATE TABLE clean_exchange_rates (
    rate_date       DATE NOT NULL,
    currency        TEXT NOT NULL,
    exchange        NUMERIC(10, 4) NOT NULL CHECK (exchange > 0),
    PRIMARY KEY (rate_date, currency)
);

INSERT INTO clean_exchange_rates (
    rate_date, currency, exchange
)
SELECT 
    TO_DATE(TRIM(rate_date), 'MM/DD/YYYY'),
    UPPER(TRIM(currency)),
    TRIM(exchange)::NUMERIC(10, 4)
FROM stg_exchange_rates;

-- 5. clean_sales
CREATE TABLE clean_sales (
    order_number    INT NOT NULL,
    line_item       INT NOT NULL CHECK (line_item > 0),
    order_date      DATE NOT NULL CHECK (order_date <= CURRENT_DATE),
    delivery_date   DATE CHECK (delivery_date >= order_date),
    customer_key    INT NOT NULL REFERENCES clean_customers(customer_key),
    store_key       INT NOT NULL REFERENCES clean_stores(store_key),
    product_key     INT NOT NULL REFERENCES clean_products(product_key),
    quantity        INT NOT NULL CHECK (quantity > 0),
    currency_code   TEXT NOT NULL,
    PRIMARY KEY (order_number, line_item),
    FOREIGN KEY (order_date, currency_code) REFERENCES clean_exchange_rates(rate_date, currency)
);

INSERT INTO clean_sales (
    order_number, line_item, order_date, delivery_date,
    customer_key, store_key, product_key, quantity, currency_code
)
SELECT 
    TRIM(order_number)::INT,
    TRIM(line_item)::INT,
    TO_DATE(TRIM(order_date), 'MM/DD/YYYY'),
    TO_DATE(NULLIF(TRIM(delivery_date), ''), 'MM/DD/YYYY'),
    TRIM(customer_key)::INT,
    TRIM(store_key)::INT,
    TRIM(product_key)::INT,
    TRIM(quantity)::INT,
    UPPER(TRIM(currency_code))
FROM stg_sales;

-- Step 3: Verify 1:1 row-count parity between stg_* and clean_* tables
SELECT 'customers'      AS entity, (SELECT COUNT(*) FROM stg_customers)      AS stg_rows, (SELECT COUNT(*) FROM clean_customers)      AS clean_rows
UNION ALL
SELECT 'products',                 (SELECT COUNT(*) FROM stg_products),                      (SELECT COUNT(*) FROM clean_products)
UNION ALL
SELECT 'stores',                   (SELECT COUNT(*) FROM stg_stores),                        (SELECT COUNT(*) FROM clean_stores)
UNION ALL
SELECT 'exchange_rates',           (SELECT COUNT(*) FROM stg_exchange_rates),                (SELECT COUNT(*) FROM clean_exchange_rates)
UNION ALL
SELECT 'sales',                    (SELECT COUNT(*) FROM stg_sales),                         (SELECT COUNT(*) FROM clean_sales);

-- Audit Note (Phase 2 — Silver Layer Row-Count Parity): Clean — 100% row parity verified between stg_* and typed/constrained clean_* tables (customers: 15,266; products: 2,517; stores: 67; exchange_rates: 11,215; sales: 62,884).


-- ============================================================================
-- PHASE 3: DATA MODELING (GOLD LAYER — STAR SCHEMA)
-- ============================================================================
-- Architecture: Pure Star Schema (no snowflaking) designed for Power BI
--   - Dimensions : dim_customers, dim_location, dim_products, dim_stores, dim_date
--   - Fact       : fact_sales (1 row per order_number + line_item = 62,884 rows)
--   - Exchange   : Pre-joined at the fact grain to store USD & local metrics
-- ============================================================================

-- Step 1: Drop Gold Layer objects in reverse dependency order for clean re-runs
DROP TABLE IF EXISTS fact_sales;
DROP TABLE IF EXISTS dim_customers;
DROP TABLE IF EXISTS dim_location;
DROP TABLE IF EXISTS dim_products;
DROP TABLE IF EXISTS dim_stores;
DROP TABLE IF EXISTS dim_date;

-- ============================================================================
-- Step 2: Build Dimension Tables (dim_*)
-- ============================================================================

-- 2a. dim_customers (Grain: 1 row per unique customer)
-- Note: Geography attributes are separated into dim_location so both dimensions
--       connect directly to fact_sales in a flat Star Schema.
CREATE TABLE dim_customers (
    customer_key    INT PRIMARY KEY,
    name            TEXT NOT NULL,
    gender          TEXT,
    birthday        DATE,
    birth_year      INT
);

INSERT INTO dim_customers (
    customer_key, name, gender, birthday, birth_year
)
SELECT 
    customer_key,
    name,
    gender,
    birthday,
    EXTRACT(YEAR FROM birthday)::INT AS birth_year
FROM clean_customers;


-- 2b. dim_location (Grain: 1 row per unique customer geography combination)
-- Note: Uses an identity surrogate key (location_key) over distinct customer
--       locations so fact_sales can filter geography in a single 1:* hop.
CREATE TABLE dim_location (
    location_key    INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    city            TEXT,
    state_code      TEXT,
    state           TEXT,
    zip_code        TEXT,
    country         TEXT,
    continent       TEXT
);

INSERT INTO dim_location (
    city, state_code, state, zip_code, country, continent
)
SELECT DISTINCT
    city,
    state_code,
    state,
    zip_code,
    country,
    continent
FROM clean_customers
ORDER BY continent, country, state, city, zip_code;


-- 2c. dim_products (Grain: 1 row per unique product)
-- Note: Historical point-in-time unit_cost_usd and unit_price_usd are stored
--       on fact_sales; dim_products retains descriptive catalog attributes.
CREATE TABLE dim_products (
    product_key     INT PRIMARY KEY,
    product_name    TEXT NOT NULL,
    brand           TEXT,
    color           TEXT,
    subcategory_key INT,
    subcategory     TEXT,
    category_key    INT,
    category        TEXT
);

INSERT INTO dim_products (
    product_key, product_name, brand, color,
    subcategory_key, subcategory, category_key, category
)
SELECT 
    product_key,
    product_name,
    brand,
    color,
    subcategory_key,
    subcategory,
    category_key,
    category
FROM clean_products;


-- 2d. dim_stores (Grain: 1 row per store, including Online channel)
CREATE TABLE dim_stores (
    store_key       INT PRIMARY KEY,
    country         TEXT NOT NULL,
    state           TEXT,
    square_meters   NUMERIC(10, 2),
    open_date       DATE NOT NULL,
    store_channel   TEXT NOT NULL
);

INSERT INTO dim_stores (
    store_key, country, state, square_meters, open_date, store_channel
)
SELECT 
    store_key,
    country,
    state,
    square_meters,
    open_date,
    CASE 
        WHEN LOWER(country) = 'online' OR square_meters IS NULL THEN 'Online'
        ELSE 'Physical'
    END AS store_channel
FROM clean_stores;


-- 2e. dim_date (Grain: 1 row per calendar day spanning min order_date to max delivery_date)
-- Note: Supports Power BI time intelligence (active link on order_date,
--       inactive link on delivery_date).
CREATE TABLE dim_date (
    date_key        DATE PRIMARY KEY,
    year            INT NOT NULL,
    quarter         INT NOT NULL,
    quarter_label   TEXT NOT NULL,
    month_num       INT NOT NULL,
    month_name      TEXT NOT NULL,
    month_short     TEXT NOT NULL,
    day_of_month    INT NOT NULL,
    day_of_week     INT NOT NULL, -- 1 = Monday .. 7 = Sunday (ISO)
    day_name        TEXT NOT NULL,
    is_weekend      BOOLEAN NOT NULL
);

INSERT INTO dim_date (
    date_key, year, quarter, quarter_label,
    month_num, month_name, month_short,
    day_of_month, day_of_week, day_name, is_weekend
)
SELECT 
    d::DATE                                         AS date_key,
    EXTRACT(YEAR FROM d)::INT                       AS year,
    EXTRACT(QUARTER FROM d)::INT                    AS quarter,
    'Q' || EXTRACT(QUARTER FROM d)::INT             AS quarter_label,
    EXTRACT(MONTH FROM d)::INT                      AS month_num,
    TO_CHAR(d, 'FMMonth')                           AS month_name,
    TO_CHAR(d, 'Mon')                               AS month_short,
    EXTRACT(DAY FROM d)::INT                        AS day_of_month,
    EXTRACT(ISODOW FROM d)::INT                     AS day_of_week,
    TO_CHAR(d, 'FMDay')                             AS day_name,
    EXTRACT(ISODOW FROM d) IN (6, 7)                AS is_weekend
FROM GENERATE_SERIES(
    (SELECT MIN(order_date) FROM clean_sales),
    (SELECT GREATEST(MAX(order_date), MAX(delivery_date)) FROM clean_sales),
    INTERVAL '1 day'
) AS d;


-- ============================================================================
-- Step 3: Build & Populate Central Fact Table (fact_sales)
-- ============================================================================
-- Grain: 1 row per order line item (order_number, line_item)
-- Joins:
--   1. clean_products       -> captures unit_cost_usd & unit_price_usd
--   2. clean_exchange_rates -> captures daily currency exchange_rate
--   3. clean_customers + dim_location (via NULL-safe IS NOT DISTINCT FROM)
--      -> assigns surrogate location_key directly to the fact row
CREATE TABLE fact_sales (
    order_number    INT NOT NULL,
    line_item       INT NOT NULL CHECK (line_item > 0),
    order_date      DATE NOT NULL REFERENCES dim_date(date_key),
    delivery_date   DATE REFERENCES dim_date(date_key),
    customer_key    INT NOT NULL REFERENCES dim_customers(customer_key),
    location_key    INT NOT NULL REFERENCES dim_location(location_key),
    store_key       INT NOT NULL REFERENCES dim_stores(store_key),
    product_key     INT NOT NULL REFERENCES dim_products(product_key),
    currency_code   TEXT NOT NULL,
    quantity        INT NOT NULL CHECK (quantity > 0),
    unit_cost_usd   NUMERIC(10, 2) NOT NULL CHECK (unit_cost_usd > 0),
    unit_price_usd  NUMERIC(10, 2) NOT NULL CHECK (unit_price_usd >= unit_cost_usd),
    exchange_rate   NUMERIC(10, 4) NOT NULL CHECK (exchange_rate > 0),
    revenue_usd     NUMERIC(12, 2) NOT NULL,
    cost_usd        NUMERIC(12, 2) NOT NULL,
    profit_usd      NUMERIC(12, 2) NOT NULL,
    revenue_local   NUMERIC(14, 2) NOT NULL,
    delivery_days   INT CHECK (delivery_days >= 0),
    PRIMARY KEY (order_number, line_item),
    CHECK (delivery_date IS NULL OR delivery_date >= order_date)
);

INSERT INTO fact_sales (
    order_number, line_item, order_date, delivery_date,
    customer_key, location_key, store_key, product_key,
    currency_code, quantity, unit_cost_usd, unit_price_usd,
    exchange_rate, revenue_usd, cost_usd, profit_usd,
    revenue_local, delivery_days
)
SELECT 
    s.order_number,
    s.line_item,
    s.order_date,
    s.delivery_date,
    s.customer_key,
    l.location_key,
    s.store_key,
    s.product_key,
    s.currency_code,
    s.quantity,
    p.unit_cost_usd,
    p.unit_price_usd,
    er.exchange                                                         AS exchange_rate,
    ROUND((s.quantity * p.unit_price_usd), 2)                           AS revenue_usd,
    ROUND((s.quantity * p.unit_cost_usd), 2)                            AS cost_usd,
    ROUND((s.quantity * (p.unit_price_usd - p.unit_cost_usd)), 2)       AS profit_usd,
    ROUND((s.quantity * p.unit_price_usd * er.exchange), 2)             AS revenue_local,
    (s.delivery_date - s.order_date)                                    AS delivery_days
FROM clean_sales s
JOIN clean_products p
  ON s.product_key = p.product_key
JOIN clean_exchange_rates er
  ON s.order_date = er.rate_date
 AND s.currency_code = er.currency
JOIN clean_customers c
  ON s.customer_key = c.customer_key
JOIN dim_location l
  ON c.city       IS NOT DISTINCT FROM l.city
 AND c.state_code IS NOT DISTINCT FROM l.state_code
 AND c.state      IS NOT DISTINCT FROM l.state
 AND c.zip_code   IS NOT DISTINCT FROM l.zip_code
 AND c.country    IS NOT DISTINCT FROM l.country
 AND c.continent  IS NOT DISTINCT FROM l.continent;


-- ============================================================================
-- Step 4: Gold Layer Row-Count & Grain Verification
-- ============================================================================
-- Confirms 0 row loss or fan-out across joins (fact_sales must equal 62,884)
SELECT 'dim_customers' AS gold_table, COUNT(*) AS row_count FROM dim_customers
UNION ALL
SELECT 'dim_location',                COUNT(*)              FROM dim_location
UNION ALL
SELECT 'dim_products',                COUNT(*)              FROM dim_products
UNION ALL
SELECT 'dim_stores',                  COUNT(*)              FROM dim_stores
UNION ALL
SELECT 'dim_date',                    COUNT(*)              FROM dim_date
UNION ALL
SELECT 'fact_sales',                  COUNT(*)              FROM fact_sales;

-- Spot-check 5 rows of fact_sales to verify USD & local currency calculations
SELECT * FROM fact_sales LIMIT 5;

-- ============================================================================
-- Step 5: Index Foreign Keys on fact_sales & Update Planner Statistics
-- ============================================================================
CREATE INDEX IF NOT EXISTS idx_fact_sales_order_date    ON fact_sales(order_date);
CREATE INDEX IF NOT EXISTS idx_fact_sales_delivery_date ON fact_sales(delivery_date);
CREATE INDEX IF NOT EXISTS idx_fact_sales_customer_key  ON fact_sales(customer_key);
CREATE INDEX IF NOT EXISTS idx_fact_sales_location_key  ON fact_sales(location_key);
CREATE INDEX IF NOT EXISTS idx_fact_sales_store_key     ON fact_sales(store_key);
CREATE INDEX IF NOT EXISTS idx_fact_sales_product_key  ON fact_sales(product_key);

ANALYZE;

-- ============================================================================
-- PHASE 4: BUSINESS REQUIREMENTS ANALYSIS 
-- ============================================================================
-- Source of Truth : fact_sales, dim_customers, dim_location, dim_products,
--                   dim_stores, dim_date
-- Global Rules    :
--   - Revenue & Profit in USD (list price & unit cost)
--   - Orders counted strictly via COUNT(DISTINCT order_number)
--   - Full-year analysis covers 2016–2020; Jan–Feb 2021 excluded or labelled
--     as partial 
--   - StoreKey 0 = Online store; physical stores = StoreKey <> 0
-- ============================================================================



-- ----------------------------------------------------------------------------
-- BR-01 | Sales Trend & 2020 YoY Decline 
-- Question: How did monthly revenue, profit and orders trend from 2016 to 2020,
--           and how large was the 2020 decline against the same months of 2019?
-- Criteria: Monthly series for revenue, profit, and distinct orders; YoY %
--           change vs. same month prior year; Jan-Feb 2021 excluded/labelled.
-- ----------------------------------------------------------------------------
WITH monthly_summary AS (
    SELECT 
        d.year,
        d.month_num,
        d.month_short                               AS month,
        ROUND(SUM(f.revenue_usd), 2)                AS revenue_usd,
        ROUND(SUM(f.profit_usd), 2)                 AS profit_usd,
        COUNT(DISTINCT f.order_number)              AS orders
    FROM fact_sales f
    JOIN dim_date d
      ON f.order_date = d.date_key
    WHERE d.year BETWEEN 2016 AND 2020              -- Excludes partial Jan-Feb 2021 (DQ-06)
    GROUP BY d.year, d.month_num, d.month_short
)
SELECT 
    year,
    month_num,
    month,
    revenue_usd,
    ROUND(
        (revenue_usd - LAG(revenue_usd, 12) OVER (ORDER BY year, month_num))
        / NULLIF(LAG(revenue_usd, 12) OVER (ORDER BY year, month_num), 0) * 100,
    2)                                              AS revenue_yoy_pct,
    profit_usd,
    ROUND(
        (profit_usd - LAG(profit_usd, 12) OVER (ORDER BY year, month_num))
        / NULLIF(LAG(profit_usd, 12) OVER (ORDER BY year, month_num), 0) * 100,
    2)                                              AS profit_yoy_pct,
    orders,
    ROUND(
        (orders - LAG(orders, 12) OVER (ORDER BY year, month_num))::NUMERIC
        / NULLIF(LAG(orders, 12) OVER (ORDER BY year, month_num), 0) * 100,
    2)                                              AS orders_yoy_pct
FROM monthly_summary
ORDER BY year, month_num;

-- ============================================================================
-- BR-01 FINDINGS & TAKEAWAYS (2016–2020 Monthly Trend & 2020 YoY Decline)
-- ============================================================================
-- 1. Seasonality Pattern (2016–2019):
--    - Sales follow a strong, recurring seasonal cycle: revenue and order
--      volume peak during the Dec–Feb holiday window (e.g., Dec 2019: $2.48M,
--      1,250 orders; Feb 2019: $2.10M, 967 orders) and drop sharply every
--      March–April (e.g., Apr 2017: $58.6K, 26 orders; Apr 2019: $149.9K, 75 orders).
--    - Comparing each month against the exact same month of the prior year
--      (LAG 12) removes this seasonal dip and isolates true business performance.
--
-- 2. Pre-2020 Expansion (2016–2019):
--    - From 2016 through 2019, monthly revenue, profit, and distinct orders
--      expanded steadily, with rapid acceleration across 2018 (up to +125.40%
--      YoY revenue in Nov 2018) and continued double-digit growth throughout
--      2019 (+16.08% to +112.23% YoY across every month).
--    - Gross margins stayed consistent at ~58%–60% (profit YoY % closely
--      tracked revenue YoY %).
--
-- 3. True Size of the 2020 Decline (Seasonality Removed):
--    - Jan–Feb 2020 started with modest positive growth (Jan: +6.60% revenue,
--      +6.36% profit, +15.13% orders; Feb: +5.92% revenue, +5.94% profit,
--      +16.24% orders).
--    - Contraction began in Mar 2020 (-20.21% revenue, -20.14% profit, -13.99%
--      orders). Despite a brief low-base bump in seasonal-trough Apr 2020
--      (+45.20% revenue, +6.67% orders on 80 vs. 75 orders), sustained and
--      deepening declines hit every month from May through Dec 2020:
--        * Revenue YoY : -44.93% (May) worsening to -85.04% (Nov), ending
--                        at -73.70% in Dec 2020 ($651.5K vs. $2.48M in Dec 2019)
--        * Profit YoY  : -44.93% (May) worsening to -85.25% (Nov), ending
--                        at -73.20% in Dec 2020 ($384.7K vs. $1.44M in Dec 2019)
--        * Orders YoY  : -43.69% (May) worsening to -81.40% (Nov), ending
--                        at -74.56% in Dec 2020 (318 vs. 1,250 orders in Dec 2019)
--    - Jan–Feb 2021 rows are excluded from this full-year series.
-- ============================================================================


-- Quick Gold Layer Schema Map (tables, columns, and data types)
SELECT 
    table_name,
    ordinal_position AS pos,
    column_name,
    data_type
FROM information_schema.columns
WHERE table_schema = 'public'
  AND (table_name LIKE 'dim_%' OR table_name = 'fact_sales')
ORDER BY table_name, ordinal_position;


-- ----------------------------------------------------------------------------
-- BR-02 | Category & Subcategory Profit Drivers 
-- Question: Which categories and subcategories generate the most profit, and
--           is that profit driven by price or by volume?
-- Criteria: Profit, units sold, average selling price (ASP), and gross margin %
--           across all 8 categories and 32 subcategories (2016–2020).
-- ----------------------------------------------------------------------------

-- Query 2A: All 8 Categories Ranked by Gross Profit (2016–2020)
SELECT 
    p.category,
    ROUND(SUM(f.profit_usd), 2)                                     AS profit_usd,
    SUM(f.quantity)                                                 AS units_sold,
    ROUND(SUM(f.revenue_usd) / NULLIF(SUM(f.quantity), 0), 2)       AS avg_selling_price_usd,
    ROUND(SUM(f.profit_usd) / NULLIF(SUM(f.revenue_usd), 0) * 100, 2) AS gross_margin_pct
FROM fact_sales f
JOIN dim_products p ON f.product_key = p.product_key
JOIN dim_date d     ON f.order_date  = d.date_key
WHERE d.year BETWEEN 2016 AND 2020
GROUP BY p.category
ORDER BY profit_usd DESC;


-- Query 2B: All 32 Subcategories Ranked by Gross Profit (2016–2020)
SELECT 
    p.category,
    p.subcategory,
    ROUND(SUM(f.profit_usd), 2)                                     AS profit_usd,
    SUM(f.quantity)                                                 AS units_sold,
    ROUND(SUM(f.revenue_usd) / NULLIF(SUM(f.quantity), 0), 2)       AS avg_selling_price_usd,
    ROUND(SUM(f.profit_usd) / NULLIF(SUM(f.revenue_usd), 0) * 100, 2) AS gross_margin_pct
FROM fact_sales f
JOIN dim_products p ON f.product_key = p.product_key
JOIN dim_date d     ON f.order_date  = d.date_key
WHERE d.year BETWEEN 2016 AND 2020
GROUP BY p.category, p.subcategory
ORDER BY profit_usd DESC;


-- Query 2C: Statistical Driver Check — Correlation of Subcategory Profit
--           with Average Selling Price (Price-Driven) vs. Units Sold (Volume-Driven)
WITH subcat_metrics AS (
    SELECT 
        p.subcategory,
        SUM(f.profit_usd)                                           AS profit_usd,
        SUM(f.quantity)                                             AS units_sold,
        SUM(f.revenue_usd) / NULLIF(SUM(f.quantity), 0)             AS avg_selling_price_usd
    FROM fact_sales f
    JOIN dim_products p ON f.product_key = p.product_key
    JOIN dim_date d     ON f.order_date  = d.date_key
    WHERE d.year BETWEEN 2016 AND 2020
    GROUP BY p.subcategory
)
SELECT 
    ROUND(CORR(profit_usd, avg_selling_price_usd)::NUMERIC, 4)      AS corr_profit_vs_price,
    ROUND(CORR(profit_usd, units_sold)::NUMERIC, 4)                 AS corr_profit_vs_volume
FROM subcat_metrics;

-- ============================================================================
-- BR-02 FINDINGS & TAKEAWAYS (Category & Subcategory Profit Drivers, 2016–2020)
-- ============================================================================
-- 1. Top Profit-Generating Categories (8 Total):
--    - Computers dominates with $11.02M gross profit (43,169 units, $436.79 ASP,
--      58.42% margin), followed by Home Appliances ($6.25M; $587.47 ASP) and
--      Cameras and camcorders ($3.84M; $369.44 ASP).
--    - Computers and Home Appliances together generate $17.27M (53.9%) of
--      total company gross profit ($32.05M across 2016–2020).
--    - Games and Toys ranks last ($388.3K profit) despite selling 22,136 units,
--      dragged down by a $32.06 ASP and 54.72% margin.
--
-- 2. Top Subcategories (32 Total):
--    - #1 Desktops ($5.50M profit, 20,175 units, $480.02 ASP) generates more
--      than 2x the #2 subcategory, Televisions ($2.59M, 5,518 units, $769.14 ASP),
--      followed by Projectors & Screens ($2.30M), Water Heaters ($2.02M),
--      Camcorders ($1.98M), and Movie DVD ($1.87M).
--
-- 3. Price vs. Volume Driver Analysis:
--    - Gross margin % is tightly banded across all 32 subcategories (53.65% to
--      62.61%), so margin rate is not the primary differentiator.
--    - Subcategory profit correlates moderately positively with both unit volume
--      (r = 0.5010) and ASP (r = 0.4227), revealing two distinct winning models:
--        * High-ASP / Big-Ticket Leaders: Televisions ($769 ASP), Projectors &
--          Screens ($790 ASP), Water Heaters ($776 ASP), and Washers & Dryers
--          ($1,794 ASP) earn $1.19M–$2.59M on modest unit volumes.
--        * High-Volume Leaders: Movie DVD (28,215 units at $108.58 ASP -> $1.87M)
--          and Bluetooth Headphones (13,482 units at $100.96 ASP -> $795.5K)
--          scale profit through high unit throughput, whereas Boxed Games (10,825
--          units at $8.32 ASP -> $50.9K) lacks the price floor to convert volume.
--        * Dual-Engine Leader: Desktops wins #1 by combining #2 unit volume
--          (20,175) with a $480.02 ASP.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- BR-03 | Top 10 Products by Profit & Consistency
-- Question: Which products rank in the top 10 by profit in each year, and how
--           many stay in the top 10 across years?
-- Criteria: Top 10 products per year (2016-2020) by gross profit + count of
--           years each listed product appears in the Top 10.
-- ----------------------------------------------------------------------------
-- ----------------------------------------------------------------------------

-- Query 3A: Top 10 Products by Profit per Year (2016–2020) with Multi-Year Count
WITH yearly_product_profit AS (
    SELECT 
        d.year,
        p.product_key,
        p.product_name,
        p.category,
        ROUND(SUM(f.profit_usd), 2)                                     AS gross_profit,
        DENSE_RANK() OVER (
            PARTITION BY d.year 
            ORDER BY SUM(f.profit_usd) DESC
        )                                                               AS yearly_rank
    FROM fact_sales f
    JOIN dim_products p ON f.product_key = p.product_key
    JOIN dim_date d     ON f.order_date  = d.date_key
    WHERE d.year BETWEEN 2016 AND 2020
    GROUP BY d.year, p.product_key, p.product_name, p.category
),
top_10_per_year AS (
    SELECT 
        year,
        yearly_rank,
        product_key,
        product_name,
        category,
        gross_profit,
        COUNT(*) OVER (PARTITION BY product_key)                        AS years_in_top_10
    FROM yearly_product_profit
    WHERE yearly_rank <= 10
)
SELECT 
    year,
    yearly_rank,
    product_key,
    product_name,
    category,
    gross_profit,
    years_in_top_10
FROM top_10_per_year
ORDER BY year, yearly_rank;


-- Query 3B: Repeat-Winner Summary (Products Appearing in Top 10 Across Multiple Years)
WITH yearly_product_profit AS (
    SELECT 
        d.year,
        p.product_key,
        p.product_name,
        p.category,
        ROUND(SUM(f.profit_usd), 2)                                     AS gross_profit,
        DENSE_RANK() OVER (
            PARTITION BY d.year 
            ORDER BY SUM(f.profit_usd) DESC
        )                                                               AS yearly_rank
    FROM fact_sales f
    JOIN dim_products p ON f.product_key = p.product_key
    JOIN dim_date d     ON f.order_date  = d.date_key
    WHERE d.year BETWEEN 2016 AND 2020
    GROUP BY d.year, p.product_key, p.product_name, p.category
)
SELECT 
    product_key,
    product_name,
    category,
    COUNT(*)                                                            AS years_in_top_10,
    STRING_AGG(year::TEXT || ' (#' || yearly_rank || ')', ', ' ORDER BY year) AS yearly_appearances,
    ROUND(SUM(gross_profit), 2)                                         AS total_top10_profit_usd
FROM yearly_product_profit
WHERE yearly_rank <= 10
GROUP BY product_key, product_name, category
ORDER BY years_in_top_10 DESC, total_top10_profit_usd DESC;


-- ============================================================================
-- BR-03 FINDINGS & TAKEAWAYS (Top 10 Products by Profit & Multi-Year Stability)
-- ============================================================================
-- 1. Breadth vs. Persistence (2016–2020):
--    - Only 23 unique products (out of 2,517) ever reached the annual Top 10
--      by gross profit across 2016–2020 (54 total appearances including ties
--      in 2016, 2017, and 2018).
--    - 14 of the 23 products (60.9%) repeated in the Top 10 across 2+ years:
--        * 5 years (1 product) : WWI Desktop PC2.33 X2330 Black (#444) — the
--                                only SKU in the Top 10 every year ($333.1K).
--        * 4 years (5 products): Adventure Works Desktop PC2.33 XD233 (Brown,
--                                Black, White) & WWI Desktop PC2.33 X2330
--                                (White, Brown) — all hit Top 10 in 2017–2020.
--        * 3 years (4 products): 2 Silver Desktop PCs + 2 Adventure Works 52"
--                                LCD HDTV X590 models (Black, Silver).
--        * 2 years (4 products): 2 Adventure Works 52" HDTV models + 2 Contoso
--                                7.2GPM Water Heaters (Green, Silver).
--        * 1 year  (9 products): Single-year appearances.
--
-- 2. Category Shift Into 2020:
--    - Leadership rotated from TVs and Water Heaters in 2016 (where only 1
--      Computer SKU made the Top 10) to 100% Computers in 2020 (9 Desktop PCs
--      plus #1 Proseware Projector 1080p LCD86 Black at $69,057.90).
-- ============================================================================

-- ----------------------------------------------------------------------------
-- BR-04 | Product Revenue Concentration / Pareto 80-20
-- Question: What share of products generates 80% of revenue?
-- Criteria: Cumulative revenue curve; exact count and % of total products
--           needed to reach 80% of cumulative USD revenue (2016–2020).
-- ----------------------------------------------------------------------------

-- Query 4A: Pareto Summary — Exact Product Count & % Generating 80% of Revenue
WITH product_revenue AS (
    SELECT 
        p.product_key,
        p.product_name,
        p.category,
        COALESCE(SUM(f.revenue_usd), 0)                         AS product_revenue_usd
    FROM dim_products p
    LEFT JOIN fact_sales f 
           ON p.product_key = f.product_key
    LEFT JOIN dim_date d   
           ON f.order_date  = d.date_key
          AND d.year BETWEEN 2016 AND 2020
    GROUP BY p.product_key, p.product_name, p.category
),
cumulative AS (
    SELECT 
        product_key,
        product_name,
        category,
        product_revenue_usd,
        ROW_NUMBER() OVER (ORDER BY product_revenue_usd DESC, product_key) AS product_rank,
        SUM(product_revenue_usd) OVER (
            ORDER BY product_revenue_usd DESC, product_key
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        )                                                       AS running_revenue_usd,
        SUM(product_revenue_usd) OVER ()                        AS grand_total_revenue_usd,
        COUNT(*) OVER ()                                        AS total_catalog_products,
        COUNT(*) FILTER (WHERE product_revenue_usd > 0) OVER () AS active_products_with_sales
    FROM product_revenue
),
with_pct AS (
    SELECT 
        *,
        running_revenue_usd / NULLIF(grand_total_revenue_usd, 0) AS cum_revenue_share
    FROM cumulative
)
SELECT 
    COUNT(*)                                                              AS products_for_80pct_revenue,
    MAX(total_catalog_products)                                           AS total_catalog_products,
    ROUND(100.0 * COUNT(*) / NULLIF(MAX(total_catalog_products), 0), 2)   AS pct_of_catalog_products,
    MAX(active_products_with_sales)                                       AS active_products_with_sales,
    ROUND(100.0 * COUNT(*) / NULLIF(MAX(active_products_with_sales), 0), 2) AS pct_of_active_products,
    ROUND(MAX(running_revenue_usd), 2)                                    AS revenue_at_cutoff_usd,
    ROUND(MAX(grand_total_revenue_usd), 2)                                AS total_revenue_usd
FROM with_pct
WHERE cum_revenue_share - (product_revenue_usd / NULLIF(grand_total_revenue_usd, 0)) < 0.80;


-- Query 4B: Full Cumulative Revenue Curve (For Power BI Pareto Chart & Verification)
WITH product_revenue AS (
    SELECT 
        p.product_key,
        p.product_name,
        p.category,
        COALESCE(SUM(f.revenue_usd), 0)                         AS product_revenue_usd
    FROM dim_products p
    LEFT JOIN fact_sales f 
           ON p.product_key = f.product_key
    LEFT JOIN dim_date d   
           ON f.order_date  = d.date_key
          AND d.year BETWEEN 2016 AND 2020
    GROUP BY p.product_key, p.product_name, p.category
),
cumulative AS (
    SELECT 
        ROW_NUMBER() OVER (ORDER BY product_revenue_usd DESC, product_key) AS product_rank,
        product_key,
        product_name,
        category,
        ROUND(product_revenue_usd, 2)                           AS product_revenue_usd,
        ROUND(SUM(product_revenue_usd) OVER (
            ORDER BY product_revenue_usd DESC, product_key
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        ), 2)                                                   AS running_revenue_usd,
        SUM(product_revenue_usd) OVER ()                        AS grand_total_revenue_usd,
        COUNT(*) OVER ()                                        AS total_products
    FROM product_revenue
)
SELECT 
    product_rank,
    ROUND(100.0 * product_rank / total_products, 2)             AS cum_product_pct,
    product_key,
    product_name,
    category,
    product_revenue_usd,
    running_revenue_usd,
    ROUND(100.0 * running_revenue_usd / NULLIF(grand_total_revenue_usd, 0), 2) AS cum_revenue_pct
FROM cumulative
ORDER BY product_rank;

-- ============================================================================
-- BR-04 FINDINGS & TAKEAWAYS (Product Revenue Concentration / Pareto, 2016–2020)
-- ============================================================================
-- 1. 80% Revenue Concentration Cutoff:
--    - 709 of 2,517 total catalog products (28.17% of all SKUs; 28.45% of the
--      2,492 active SKUs with sales) generate 80.01% ($44,608,689.87) of
--      total 2016–2020 USD revenue ($55,755,479.59).
--    - Rather than a strict 80/20 split, revenue follows an ~80/28 distribution.
--
-- 2. Curve Milestones & Long Tail:
--    - Top 14 SKUs  (0.56% of catalog) -> 10.01% of revenue ($5.58M)
--    - Top 225 SKUs (8.94% of catalog) -> 50.08% of revenue ($27.92M)
--    - Bottom 1,808 SKUs (71.83%)      -> 19.99% of revenue ($11.15M), including
--      25 zero-sale SKUs (ranks 2,493–2,517, mostly Home Appliances lamps)
--      that generated $0.00 across 2016–2020.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- BR-05 | Online Channel Shift
-- Question: How has the online share of orders and revenue changed, and did
--           2020 accelerate the shift online?
-- Criteria: Annual online share (StoreKey = 0) of distinct orders and USD
--           revenue (2016–2020) + 2019 vs. 2020 percentage-point (pp) change.
-- ----------------------------------------------------------------------------
WITH yearly_channel AS (
    SELECT 
        d.year,
        COUNT(DISTINCT f.order_number)                                          AS total_orders,
        COUNT(DISTINCT CASE WHEN f.store_key = 0 THEN f.order_number END)       AS online_orders,
        ROUND(SUM(f.revenue_usd), 2)                                            AS total_revenue_usd,
        ROUND(SUM(CASE WHEN f.store_key = 0 THEN f.revenue_usd ELSE 0 END), 2)  AS online_revenue_usd
    FROM fact_sales f
    JOIN dim_date d 
      ON f.order_date = d.date_key
    WHERE d.year BETWEEN 2016 AND 2020
    GROUP BY d.year
),
channel_shares AS (
    SELECT 
        year,
        total_orders,
        online_orders,
        ROUND(100.0 * online_orders / NULLIF(total_orders, 0), 2)               AS online_order_share_pct,
        total_revenue_usd,
        online_revenue_usd,
        ROUND(100.0 * online_revenue_usd / NULLIF(total_revenue_usd, 0), 2)     AS online_revenue_share_pct
    FROM yearly_channel
)
SELECT 
    year,
    total_orders,
    online_orders,
    online_order_share_pct,
    ROUND(
        online_order_share_pct - LAG(online_order_share_pct, 1) OVER (ORDER BY year),
    2)                                                                          AS order_share_yoy_pp_change,
    total_revenue_usd,
    online_revenue_usd,
    online_revenue_share_pct,
    ROUND(
        online_revenue_share_pct - LAG(online_revenue_share_pct, 1) OVER (ORDER BY year),
    2)                                                                          AS revenue_share_yoy_pp_change
FROM channel_shares
ORDER BY year;
-- ============================================================================
-- BR-05 FINDINGS & TAKEAWAYS (Online Channel Shift, 2016–2020)
-- ============================================================================
-- 1. Steady Multi-Year Online Expansion (2016–2020):
--    - Online order share (StoreKey = 0) rose consistently every year from
--      16.61% in 2016 (476 / 2,865 orders) to 23.11% in 2020 (1,071 / 4,635
--      orders), a cumulative gain of +6.50 percentage points (pp).
--    - Online revenue share rose in parallel from 16.83% in 2016 ($1.17M /
--      $6.95M) to 22.27% in 2020 ($2.07M / $9.29M), a cumulative gain of
--      +5.44 percentage points (pp).
--
-- 2. 2019 vs. 2020 Shift — No Pandemic Acceleration:
--    - From 2019 to 2020, online order share edged up +1.02 pp (22.09% ->
--      23.11%) and online revenue share rose +0.87 pp (21.40% -> 22.27%).
--    - Rather than accelerating, 2020's share gain was smaller than every prior
--      annual step (+3.02 pp in 2017, +1.24 pp in 2018, +1.22 pp in 2019 for
--      orders). In absolute terms, online orders fell 46.6% (2,006 -> 1,071)
--      and online revenue fell 47.0% ($3.91M -> $2.07M), showing that e-commerce
--      did not offset the 2020 physical-store contraction.
-- ============================================================================



-- ----------------------------------------------------------------------------
-- BR-06 | Customer RFM Segmentation
-- Question: Which customers are high-value, loyal, at risk or lost?
-- Criteria:
--   - Include only the 11,887 purchasing customers (exclude 3,379 with 0 orders; DQ-05).
--   - Reference snapshot date: '2021-02-20'.
--   - Recency (days since last order) & Monetary (total USD revenue): 1-5 quintiles.
--   - Frequency (distinct orders): explicit tiers (1->1, 2->2, 3->3, 4->4, 5+->5).
--   - Assign 1 named segment per customer; report segment counts & revenue share.
-- ----------------------------------------------------------------------------

-- Query 6A: Executive RFM Segment Summary (Counts, Customer Share %, Revenue Share %)
WITH purchasing_cust AS (
    SELECT 
        f.customer_key,
        ('2021-02-20'::DATE - MAX(f.order_date))            AS recency_days,
        COUNT(DISTINCT f.order_number)                      AS frequency_orders,
        SUM(f.revenue_usd)                                  AS monetary_usd
    FROM fact_sales f
    JOIN dim_customers c 
      ON f.customer_key = c.customer_key
    WHERE f.order_date <= '2021-02-20'::DATE
    GROUP BY f.customer_key
),
rfm_scores AS (
    SELECT 
        customer_key,
        recency_days,
        frequency_orders,
        monetary_usd,
        NTILE(5) OVER (ORDER BY recency_days DESC, customer_key) AS r_score,
        CASE 
            WHEN frequency_orders = 1 THEN 1
            WHEN frequency_orders = 2 THEN 2
            WHEN frequency_orders = 3 THEN 3
            WHEN frequency_orders = 4 THEN 4
            ELSE 5
        END                                                 AS f_score,
        NTILE(5) OVER (ORDER BY monetary_usd ASC, customer_key)  AS m_score
    FROM purchasing_cust
),
rfm_segmented AS (
    SELECT 
        *,
        CASE 
            WHEN r_score >= 4 AND f_score >= 4 AND m_score >= 4 
                THEN 'Champions'
            WHEN f_score >= 3 AND r_score >= 3 
                THEN 'Loyal Customers'
            WHEN r_score >= 4 AND f_score IN (2, 3) 
                THEN 'Potential Loyalists'
            WHEN r_score >= 4 AND f_score = 1 
                THEN 'New / Recent Customers'
            WHEN r_score <= 2 AND (f_score >= 3 OR m_score >= 4) 
                THEN 'At Risk'
            ELSE 'Hibernating / Lost'
        END                                                 AS rfm_segment
    FROM rfm_scores
)
SELECT 
    rfm_segment,
    COUNT(*)                                                AS customer_count,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2)      AS customer_share_pct,
    ROUND(SUM(monetary_usd), 2)                             AS total_revenue_usd,
    ROUND(100.0 * SUM(monetary_usd) / SUM(SUM(monetary_usd)) OVER (), 2) AS revenue_share_pct,
    ROUND(AVG(recency_days), 0)                             AS avg_recency_days,
    ROUND(AVG(frequency_orders), 2)                         AS avg_orders,
    ROUND(AVG(monetary_usd), 2)                             AS avg_spend_usd
FROM rfm_segmented
GROUP BY rfm_segment
ORDER BY total_revenue_usd DESC;

-- ============================================================================
-- BR-06 FINDINGS & TAKEAWAYS (Customer RFM Segmentation, Snapshot 2021-02-20)
-- ============================================================================
-- 1. Population & Reconciliation:
--    - Evaluated all 11,887 purchasing customers (3,379 zero-order accounts
--      excluded per DQ-05), reconciling 100% of total USD revenue ($55,755,479.59).
--
-- 2. Segment Distribution & Revenue Concentration:
--    - Loyal Customers (2,097 | 17.64% of buyers): $13.68M (24.53% of revenue),
--      averaging 3.40 orders, $6,521.40 spend, and 361 days since last order.
--    - Champions (1,112 | 9.35% of buyers): $12.95M (23.23% of revenue),
--      averaging 5.01 orders, $11,644.98 spend ($11.6K/customer), and 251 days
--      recency. Combined with Loyal Customers, 26.99% of customers drive 47.76%
--      ($26.62M) of all revenue.
--    - At Risk (1,620 | 13.63% of buyers): $12.33M (22.12% of revenue), high-
--      value past buyers ($7,613.79 avg spend, 2.26 orders) inactive for an
--      average of 925 days — top priority for win-back campaigns.
--    - Hibernating / Lost (4,685 | 39.41% of buyers): $9.12M (16.35% of revenue),
--      mostly one-time/low-frequency buyers (1.34 avg orders, $1,945.86 spend)
--      inactive for an average of 871 days.
--    - Potential Loyalists (1,346 | 11.32% of buyers): $5.69M (10.20% of revenue),
--      recent 2-order buyers ($4,224.77 avg spend, 285 days recency).
--    - New / Recent Customers (1,027 | 8.64% of buyers): $1.99M (3.58% of revenue),
--      recent 1-order buyers ($1,941.25 avg spend, 290 days recency).
-- ============================================================================

-- View 1: Customer RFM Segmentation (11,887 Purchasing Customers)
CREATE OR REPLACE VIEW gold_customer_rfm AS
WITH purchasing_cust AS (
    SELECT 
        f.customer_key,
        ('2021-02-20'::DATE - MAX(f.order_date))            AS recency_days,
        COUNT(DISTINCT f.order_number)                      AS frequency_orders,
        ROUND(SUM(f.revenue_usd), 2)                        AS monetary_usd
    FROM fact_sales f
    WHERE f.order_date <= '2021-02-20'::DATE
    GROUP BY f.customer_key
),
rfm_scores AS (
    SELECT 
        customer_key,
        recency_days,
        frequency_orders,
        monetary_usd,
        NTILE(5) OVER (ORDER BY recency_days DESC, customer_key) AS r_score,
        CASE 
            WHEN frequency_orders = 1 THEN 1
            WHEN frequency_orders = 2 THEN 2
            WHEN frequency_orders = 3 THEN 3
            WHEN frequency_orders = 4 THEN 4
            ELSE 5
        END                                                 AS f_score,
        NTILE(5) OVER (ORDER BY monetary_usd ASC, customer_key)  AS m_score
    FROM purchasing_cust
)
SELECT 
    customer_key,
    recency_days,
    frequency_orders,
    monetary_usd,
    r_score,
    f_score,
    m_score,
    CASE 
        WHEN r_score >= 4 AND f_score >= 4 AND m_score >= 4 THEN 'Champions'
        WHEN f_score >= 3 AND r_score >= 3                  THEN 'Loyal Customers'
        WHEN r_score >= 4 AND f_score IN (2, 3)             THEN 'Potential Loyalists'
        WHEN r_score >= 4 AND f_score = 1                   THEN 'New / Recent Customers'
        WHEN r_score <= 2 AND (f_score >= 3 OR m_score >= 4) THEN 'At Risk'
        ELSE 'Hibernating / Lost'
    END                                                     AS rfm_segment
FROM rfm_scores;


-- View 2: Product Pareto Curve (2016–2020)
CREATE OR REPLACE VIEW gold_product_pareto AS
WITH product_revenue AS (
    SELECT 
        p.product_key,
        p.product_name,
        p.category,
        p.subcategory,
        COALESCE(SUM(f.revenue_usd), 0)                     AS product_revenue_usd
    FROM dim_products p
    LEFT JOIN fact_sales f 
           ON p.product_key = f.product_key
    LEFT JOIN dim_date d   
           ON f.order_date  = d.date_key
          AND d.year BETWEEN 2016 AND 2020
    GROUP BY p.product_key, p.product_name, p.category, p.subcategory
),
cumulative AS (
    SELECT 
        ROW_NUMBER() OVER (ORDER BY product_revenue_usd DESC, product_key) AS product_rank,
        product_key,
        product_name,
        category,
        subcategory,
        ROUND(product_revenue_usd, 2)                       AS product_revenue_usd,
        ROUND(SUM(product_revenue_usd) OVER (
            ORDER BY product_revenue_usd DESC, product_key
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        ), 2)                                               AS running_revenue_usd,
        SUM(product_revenue_usd) OVER ()                    AS grand_total_revenue_usd,
        COUNT(*) OVER ()                                    AS total_products
    FROM product_revenue
)
SELECT 
    product_rank,
    ROUND(100.0 * product_rank / total_products, 2)         AS cum_product_pct,
    product_key,
    product_name,
    category,
    subcategory,
    product_revenue_usd,
    running_revenue_usd,
    ROUND(100.0 * running_revenue_usd / NULLIF(grand_total_revenue_usd, 0), 2) AS cum_revenue_pct
FROM cumulative;



