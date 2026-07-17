/* ============================================================
   MONDAY COFFEE — INDIA EXPANSION STRATEGY
   Step 1: SQL — City-Level KPI Extraction
   Tables: sales, customers, city, products
   ============================================================ */

/* ------------------------------------------------------------
   0. Schema reference (for context — not required to run)
   sales(sale_id, sale_date, product_id, customer_id, total, rating)
   customers(customer_id, customer_name, city_id)
   city(city_id, city_name, population, estimated_rent, city_rank)
   products(product_id, product_name, price)
   ------------------------------------------------------------ */


/* ------------------------------------------------------------
   1. MASTER CITY KPI TABLE
   Revenue, transactions, unique customers, AOV, avg rating
   ------------------------------------------------------------ */
SELECT
    c.city_name,
    ROUND(SUM(s.total), 0)                                   AS total_revenue,
    COUNT(DISTINCT s.sale_id)                                AS total_transactions,
    COUNT(DISTINCT cu.customer_id)                           AS unique_customers,
    ROUND(SUM(s.total) * 1.0 / COUNT(DISTINCT s.sale_id), 0) AS avg_order_value,
    ROUND(AVG(s.rating), 2)                                  AS avg_rating,
    c.population,
    c.estimated_rent
FROM sales s
JOIN customers cu ON s.customer_id = cu.customer_id
JOIN city c        ON cu.city_id   = c.city_id
GROUP BY c.city_name, c.population, c.estimated_rent
ORDER BY total_revenue DESC;


/* ------------------------------------------------------------
   2. REPEAT PURCHASE RATE BY CITY
   % of customers in a city who placed more than 1 order
   ------------------------------------------------------------ */
WITH customer_orders AS (
    SELECT
        cu.city_id,
        s.customer_id,
        COUNT(s.sale_id) AS orders_placed
    FROM sales s
    JOIN customers cu ON s.customer_id = cu.customer_id
    GROUP BY cu.city_id, s.customer_id
)
SELECT
    c.city_name,
    COUNT(*)                                                       AS total_customers,
    SUM(CASE WHEN co.orders_placed > 1 THEN 1 ELSE 0 END)          AS repeat_customers,
    ROUND(
        100.0 * SUM(CASE WHEN co.orders_placed > 1 THEN 1 ELSE 0 END)
        / COUNT(*), 1
    )                                                               AS repeat_purchase_rate_pct
FROM customer_orders co
JOIN city c ON co.city_id = c.city_id
GROUP BY c.city_name
ORDER BY repeat_purchase_rate_pct DESC;


/* ------------------------------------------------------------
   3. MONTHLY REVENUE TREND BY CITY
   Feeds the Power BI seasonality line chart (Page 2)
   ------------------------------------------------------------ */
SELECT
    strftime('%Y-%m', s.sale_date) AS sale_month,
    c.city_name,
    ROUND(SUM(s.total), 0)         AS monthly_revenue,
    COUNT(DISTINCT s.sale_id)      AS monthly_transactions
FROM sales s
JOIN customers cu ON s.customer_id = cu.customer_id
JOIN city c        ON cu.city_id   = c.city_id
GROUP BY sale_month, c.city_name
ORDER BY sale_month, monthly_revenue DESC;


/* ------------------------------------------------------------
   4. PRODUCT MIX BY CITY
   Feeds the Power BI donut chart (Page 2)
   ------------------------------------------------------------ */
SELECT
    c.city_name,
    p.product_name,
    COUNT(s.sale_id)        AS units_sold,
    ROUND(SUM(s.total), 0)  AS product_revenue
FROM sales s
JOIN customers cu ON s.customer_id = cu.customer_id
JOIN city c        ON cu.city_id   = c.city_id
JOIN products p    ON s.product_id = p.product_id
GROUP BY c.city_name, p.product_name
ORDER BY c.city_name, product_revenue DESC;


/* ------------------------------------------------------------
   5. RENT-EFFICIENCY VIEW
   Revenue generated per rupee of estimated monthly rent —
   the single ratio that flags cities like Bangalore as
   expensive relative to what they return.
   ------------------------------------------------------------ */
SELECT
    c.city_name,
    ROUND(SUM(s.total), 0)                                    AS total_revenue,
    c.estimated_rent,
    ROUND(SUM(s.total) * 1.0 / c.estimated_rent, 2)           AS revenue_per_rent_rupee
FROM sales s
JOIN customers cu ON s.customer_id = cu.customer_id
JOIN city c        ON cu.city_id   = c.city_id
GROUP BY c.city_name, c.estimated_rent
ORDER BY revenue_per_rent_rupee DESC;


/* ------------------------------------------------------------
   6. CUSTOMER SATISFACTION BY CITY
   Average product rating — proxy for service/market fit
   ------------------------------------------------------------ */
SELECT
    c.city_name,
    ROUND(AVG(s.rating), 2) AS avg_rating,
    COUNT(s.sale_id)        AS ratings_count
FROM sales s
JOIN customers cu ON s.customer_id = cu.customer_id
JOIN city c        ON cu.city_id   = c.city_id
GROUP BY c.city_name
ORDER BY avg_rating DESC;


/* ------------------------------------------------------------
   7. FINAL COMBINED EXPORT FOR THE PYTHON SCORING MODEL
   Revenue KPIs + repeat purchase rate in one result set.
   Export this query's output as city_kpis.csv — that's the
   exact file 02_scoring_model.py reads in Step 2.
   ------------------------------------------------------------ */
WITH revenue_kpis AS (
    SELECT
        c.city_id, c.city_name, c.population, c.estimated_rent,
        SUM(s.total)                                       AS total_revenue,
        COUNT(DISTINCT s.sale_id)                          AS total_transactions,
        COUNT(DISTINCT cu.customer_id)                     AS unique_customers,
        SUM(s.total) * 1.0 / COUNT(DISTINCT s.sale_id)     AS avg_order_value,
        AVG(s.rating)                                      AS avg_rating
    FROM sales s
    JOIN customers cu ON s.customer_id = cu.customer_id
    JOIN city c        ON cu.city_id   = c.city_id
    GROUP BY c.city_id, c.city_name, c.population, c.estimated_rent
),
repeat_kpis AS (
    SELECT
        city_id,
        100.0 * SUM(CASE WHEN orders_placed > 1 THEN 1 ELSE 0 END) / COUNT(*) AS repeat_purchase_rate_pct
    FROM (
        SELECT cu.city_id AS city_id, s.customer_id, COUNT(s.sale_id) AS orders_placed
        FROM sales s
        JOIN customers cu ON s.customer_id = cu.customer_id
        GROUP BY cu.city_id, s.customer_id
    ) per_customer
    GROUP BY city_id
)
SELECT
    r.city_name,
    r.population,
    r.estimated_rent,
    r.total_revenue,
    r.total_transactions,
    r.unique_customers,
    ROUND(r.avg_order_value, 0)  AS avg_order_value,
    ROUND(r.avg_rating, 2)       AS avg_rating,
    ROUND(rp.repeat_purchase_rate_pct, 1) AS repeat_purchase_rate_pct
FROM revenue_kpis r
JOIN repeat_kpis rp ON r.city_id = rp.city_id
ORDER BY r.total_revenue DESC;
