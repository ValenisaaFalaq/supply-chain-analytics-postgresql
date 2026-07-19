# Supply Chain & Inventory Analytics with PostgreSQL

![PostgreSQL](https://img.shields.io/badge/PostgreSQL-4169E1?style=flat&logo=postgresql&logoColor=white)
![SQL](https://img.shields.io/badge/SQL-Advanced-blue)
![ELT](https://img.shields.io/badge/Pipeline-ELT-orange)
![Data Modeling](https://img.shields.io/badge/Data%20Modeling-3NF-green)
![Data Quality](https://img.shields.io/badge/Data%20Quality-Validated-brightgreen)
![Analytics](https://img.shields.io/badge/Analytics-Business%20Insights-purple)

An end-to-end SQL analytics project that transforms a raw, denormalized supply chain dataset into a normalized relational warehouse in PostgreSQL, then uses it to answer real logistics, fraud, and customer-value questions.

---

## Project Overview

This project converts the flat DataCo Smart Supply Chain CSV into a normalized PostgreSQL schema. This ensures reliable reporting by addressing issues like double-counting and inconsistent aggregation found in flat files. It demonstrates the full data engineering lifecycle: staging, validating, modeling, and exposing data through reusable views.

---

## Business Background

Supply chain and e-commerce operations face a recurring set of pressures that this project addresses directly:

- **Logistics delays** — Quantifying delivery performance.
- **Inventory & catalog visibility** — Grouping products into categories and departments reliably.
- **Fraud risk** — Analyzing patterns in canceled or flagged orders.
- **Operational decision-making** — Providing trustworthy views for leadership.

The business goal is straightforward: turn a raw export into a schema and query layer that supports repeatable answers to "are we losing money on discounts," "who are our highest-risk customers," and "where is our logistics network failing."

---

## Dataset

| Attribute                   | Detail                                                                                                                                                                                                                                                                 |
| --------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Source**                  | DataCo Smart Supply Chain Dataset (public supply chain/e-commerce dataset)                                                                                                                                                                                             |
| **Format**                  | Single flat CSV, `LATIN1` encoding                                                                                                                                                                                                                                     |
| **Grain**                   | One row per order line item (order + product + shipment attributes flattened together)                                                                                                                                                                                 |
| **Main entities extracted** | Departments, Categories, Products, Customers, Orders, Order Items, Shippings                                                                                                                                                                                           |
| **Key columns**             | `order_id`, `customer_id`, `product_card_id`, `category_id`, `department_id`, `order_date`, `order_status`, `delivery_status`, `days_for_shipping_real`, `days_for_shipment_scheduled`, `late_delivery_risk`, `sales`, `order_item_discount`, `order_profit_per_order` |
| **Link**                    | [DataCo Smart Supply Chain Dataset](https://www.kaggle.com/datasets/shashwatwork/dataco-smart-supply-chain-for-big-data-analysis)                                                                                                                                      |

---

## Data Architecture

```
Raw CSV (DataCoSupplyChainDataset.csv)
        │
Staging Table (staging_supply_chain)
        │   flat, denormalized, 1 row per order item
Cleaning & Validation
        │   nulls, duplicates, referential checks, range checks
Normalized Tables (3NF)
        │   departments → categories → products
        │   customers → orders → order_items
        │   orders → shippings
Business Views & Queries
        (daily sales, shipping performance, risk profiling, fraud, RFM, YoY growth...)
```

The architecture follows an ELT process: Raw CSV → Staging Table → Cleaning & Validation → Normalized Tables (3NF) → Business Views. Normalizing into Third Normal Form (3NF) eliminates redundancy and improves scalability, data consistency, and query performance.

---

## Entity Relationship Diagram

![ERD](assets/ERD.png)

The schema is organized around two hierarchies that converge at `order_items`:

- **Product hierarchy**: `departments (1) → (M) categories (1) → (M) products`
- **Customer/order hierarchy**: `customers (1) → (M) orders (1) → (M) order_items`
- **Fulfillment**: `orders (1) → (M) shippings`, capturing scheduled vs. actual delivery performance per order
- **Fact table**: `order_items` is the transactional grain, linking `orders` and `products`, and carrying `quantity`, `sales_raw`, `discount`, and `net_profit`

This structure lets a query traverse from a single order item all the way up to its department, or from a customer down to every shipment they've ever received, without any duplicated attribute data.

---

## ELT Pipeline

**Extract** — Raw data is pulled directly from the source CSV using PostgreSQL's native bulk loader:

```sql
COPY staging_supply_chain
FROM 'C:\Data Supply\DataCoSupplyChainDataset.csv'
DELIMITER ','
CSV HEADER
ENCODING 'LATIN1';
```

Specifying `ENCODING 'LATIN1'` explicitly is a deliberate detail — the DataCo dataset is known to contain non-UTF8 characters (accented names, special characters), and without this the load would fail or silently corrupt text fields.

**Load** — Data is loaded into a 50+ column staging table mirroring the raw file.

**Transform** — Normalized tables are populated with targeted `INSERT ... SELECT DISTINCT` statements, each scoped to one entity:

```sql
INSERT INTO orders (order_id, customer_id, order_date, order_status, payment_type)
SELECT DISTINCT
    order_id,
    customer_id,
    CAST(TO_TIMESTAMP(order_date, 'MM/DD/YYYY HH24:MI') AS TIMESTAMP),
    order_status,
    type
FROM staging_supply_chain
WHERE order_id IS NOT NULL;
```

---

## Data Quality

Every transformation is followed by an explicit validation query rather than an assumption that the load "just worked":

| Check                           | Query Logic                                                 | Result    |
| ------------------------------- | ----------------------------------------------------------- | --------- |
| **Invalid quantities**          | `quantity <= 0` on `order_items`                            | 0 rows    |
| **Discount exceeds sale price** | `discount > sales_raw` on `order_items`                     | 0 rows    |
| **Referential integrity**       | `LEFT JOIN orders` on `order_items` to detect orphaned rows | 0 orphans |
| **Missing order attributes**    | NULL check on `order_status`, `order_date`                  | 0 missing |
| **Missing shipping status**     | NULL check on `delivery_status`                             | 0 missing |

---

## Business Insights

Five analyses were selected from the query set to showcase distinct SQL techniques and business value.

### 1. RFM Analysis (Recency, Frequency, Monetary)

![query18](assets/query_results18.png)

- **Business Question**: Which customers are the most valuable and how recently/frequently do they engage?
- **SQL Technique**: CTE with `CROSS JOIN` against a single "reference date" row, `EXTRACT(DAY FROM ...)` for recency, `COUNT(DISTINCT order_id)` for frequency, `SUM()` for monetary value.
- **Business Insight**: Surfaces the top 20 customers ranked by total spend alongside how recently and how often they buy — the foundation of any customer segmentation strategy.
- **Business Impact**: Enables targeted retention campaigns for high-value customers before they churn.

### 2. Pareto Analysis (80/20 Revenue Concentration)

![query16](assets/query_results16.png)

- **Business Question**: Do the top 20% of customers really generate 80% of revenue?
- **SQL Technique**: Window functions — `SUM(total_spent) OVER (ORDER BY total_spent DESC)` for a running cumulative total, divided by `SUM(total_spent) OVER ()` for the grand total.
- **Business Insight**: Identifies exactly which customers make up the revenue-critical segment, without needing a separate ranking or percentile query.
- **Business Impact**: Justifies prioritized account management and risk mitigation for a small, high-value customer base.

### 3. Year-over-Year Sales Growth

![query21](assets/query_results21.png)

- **Business Question**: How is revenue trending this year compared to the same month last year?
- **SQL Technique**: `LAG(total_sales) OVER (PARTITION BY sales_month ORDER BY sales_year)` to compare each month against its prior-year counterpart, with `NULLIF` guarding the growth-rate division.
- **Business Insight**: Produces a month-by-month YoY growth percentage without a self-join.
- **Business Impact**: Gives finance a direct, trend-aware view of seasonal performance rather than raw totals.

### 4. Fraud Timing Pattern (Weekday vs. Weekend)

![query27](assets/query_results27.png)

- **Business Question**: Are `SUSPECTED_FRAUD` transactions more likely to occur on weekends?
- **SQL Technique**: `EXTRACT(ISODOW FROM order_date)` to classify each order into weekday/weekend inside a CTE, then aggregate fraud rate by day type.
- **Business Insight**: Quantifies whether fraud risk is time-dependent, which raw status counts alone wouldn't reveal.
- **Business Impact**: Supports risk-based transaction review rules (e.g., stricter review thresholds on weekend orders).

### 5. "Loyal but Unlucky" — VIP Customers with High Late-Delivery Rates

![query32](assets/query_results32.png)

- **Business Question**: Which of our top 100 highest-spending customers are also experiencing the worst delivery performance?
- **SQL Technique**: CTE ranking customers by lifetime spend (`LIMIT 100`), joined across `customers`, `orders`, and `shippings` to compute a per-customer late-delivery ratio.
- **Business Insight**: Connects two normally-separate domains — customer value and logistics performance — into a single at-risk-of-churn list.
- **Business Impact**: Flags high-value customers for proactive service recovery before a bad delivery experience turns into churn.

---

## Folder Structure

```
supply-chain-analytics-postgresql/
│
├── dataset/
│   └── DataCoSupplyChainDataset.csv
│
├── sql/
│   ├── 01_staging_and_ddl.sql
│   ├── 02_elt_transform.sql
│   ├── 03_data_quality_checks.sql
│   └── 04_business_queries.sql
│
├── images/
│   └── erd.png
│
└── README.md
```

---

## Technologies Used

| Technology              | Purpose                                                                                                          |
| ----------------------- | ---------------------------------------------------------------------------------------------------------------- |
| PostgreSQL              | Relational database engine, staging, and query execution                                                         |
| SQL (DDL/DML)           | Schema design, constraints, transformation logic                                                                 |
| CTEs & Window Functions | RFM, Pareto, YoY growth, moving averages, ranking                                                                |
| Views                   | Reusable reporting layer (`vw_daily_transaction_summary`, `vw_shipping_performance`, `vw_customer_risk_profile`) |
| CSV / `COPY`            | Bulk data ingestion from flat file source                                                                        |

---

## How to Run

1. **Install PostgreSQL** (v13+ recommended) and ensure `psql` or a client like pgAdmin/DBeaver is available.

2. **Create the database:**

   ```sql
   CREATE DATABASE supply_chain_analytics;
   ```

3. **Download the dataset** from the source link above and place it in a local `dataset/` folder. Update the `COPY ... FROM` file path in the staging script to match your local path.

4. **Run the scripts in order:**

   ```bash
   psql -d supply_chain_analytics -f sql/01_staging_and_ddl.sql
   psql -d supply_chain_analytics -f sql/02_elt_transform.sql
   psql -d supply_chain_analytics -f sql/03_data_quality_checks.sql
   psql -d supply_chain_analytics -f sql/04_business_queries.sql
   ```

5. **Expected output:**
   - Step 1 creates the staging table and all seven normalized tables.
   - Step 2 loads the CSV and populates every normalized table with validated, deduplicated records.
   - Step 3 returns all-zero counts for duplicates, orphaned records, and missing required fields — confirming a clean load.
   - Step 4 returns the analytical result sets (RFM table, Pareto customers, YoY growth trend, fraud patterns, VIP delivery risk, etc.).

---
