
-- Daily Sales 
CREATE OR REPLACE VIEW public.vw_daily_transaction_summary AS
SELECT 
    CAST(o.order_date AS DATE) AS transaction_date,
    c.customer_segment,
    COUNT(DISTINCT o.order_id) AS total_transactions,
    SUM(oi.quantity) AS total_items_sold,
    SUM(oi.sales_raw) AS gross_sales,
    SUM(oi.discount) AS total_discounts,
    SUM(oi.net_profit) AS net_profit,
    ROUND(SUM(oi.net_profit) / NULLIF(COUNT(DISTINCT o.order_id), 0), 2) AS avg_profit_per_order
FROM public.orders o
JOIN public.customers c ON o.customer_id = c.customer_id
JOIN public.order_items oi ON o.order_id = oi.order_id
GROUP BY CAST(o.order_date AS DATE), c.customer_segment;

--view
SELECT * FROM public.vw_daily_transaction_summary LIMIT 50;

--Supply Chain & Shipping Performance
CREATE OR REPLACE VIEW public.vw_shipping_performance AS
SELECT 
    o.order_id,
    o.order_date,
    c.customer_country,
    c.customer_city,
    s.delivery_status,
    s.days_scheduled,
    s.days_real,
    (s.days_real - s.days_scheduled) AS delay_days,
    CASE 
        WHEN s.days_real > s.days_scheduled THEN 'Late Delivery'
        WHEN s.days_real < s.days_scheduled THEN 'Early Delivery'
        ELSE 'On-Time' 
    END AS shipment_accuracy_flag
FROM public.orders o
JOIN public.shippings s ON o.order_id = s.order_id
JOIN public.customers c ON o.customer_id = c.customer_id;

--view
SELECT * FROM public.vw_shipping_performance  LIMIT 50;

--Customer Fraud & Cancellation Risk
CREATE OR REPLACE VIEW public.vw_customer_risk_profile AS
WITH CustomerStats AS (
    SELECT 
        c.customer_id,
        CONCAT(c.customer_fname, ' ', c.customer_lname) AS full_name,
        COUNT(o.order_id) AS lifetime_orders,
        SUM(CASE WHEN o.order_status = 'SUSPECTED_FRAUD' THEN 1 ELSE 0 END) AS fraud_attempts,
        SUM(CASE WHEN o.order_status = 'CANCELED' THEN 1 ELSE 0 END) AS cancellations
    FROM public.customers c
    LEFT JOIN public.orders o ON c.customer_id = o.customer_id
    GROUP BY c.customer_id, c.customer_fname, c.customer_lname
)
SELECT 
    customer_id,
    full_name,
    lifetime_orders,
    fraud_attempts,
    cancellations,
    ROUND((fraud_attempts::NUMERIC / NULLIF(lifetime_orders, 0)) * 100, 2) AS fraud_rate_percentage
FROM CustomerStats
WHERE lifetime_orders > 0;

--view
SELECT * FROM public.vw_customer_risk_profile LIMIT 50;

--Top 5 Negara yang memiliki keterlambatan pengiriman tertinggi
SELECT 
    c.customer_country,
    COUNT(s.order_id) AS total_orders,
    SUM(CASE WHEN s.late_risk = TRUE THEN 1 ELSE 0 END) AS total_late_orders,
    ROUND(SUM(CASE WHEN s.late_risk = TRUE THEN 1 ELSE 0 END)::NUMERIC / COUNT(s.order_id) * 100, 2) AS late_ratio_percentage
FROM public.shippings s
JOIN public.orders o ON s.order_id = o.order_id
JOIN public.customers c ON o.customer_id = c.customer_id
GROUP BY c.customer_country
HAVING COUNT(s.order_id) > 100
ORDER BY late_ratio_percentage DESC
LIMIT 5;

--Rata-rata waktu yang dibutuhkan untuk pengiriman aktual dibandingkan jadwal berdasarkan mode pengiriman

SELECT
	delivery_status,
	ROUND(AVG(days_scheduled), 2) AS avg_scheduled_days,
	ROUND(AVG(days_real), 2) AS avg_actual_days,
	ROUND(AVG(days_real - days_scheduled), 2) AS avg_deviation_days
FROM public.shippings
GROUP BY delivery_status
ORDER BY avg_deviation_days DESC;

--Tren keterlambatan pengiriman dari bulan ke bulan

WITH MonthlyLate AS (
	SELECT
		TO_CHAR(o.order_date, 'YYYY-MM') AS order_month,
		COUNT(s.order_id) AS late_orders
	FROM public.orders o
	JOIN public.shippings s ON o.order_id = s.order_id
	WHERE s.late_risk = TRUE
	GROUP BY TO_CHAR(o.order_date, 'YYYY-MM')
)
SELECT
	order_month,
	late_orders,
	LAG(late_orders) OVER (ORDER BY order_month) AS prev_month_late_orders,
	ROUND(((late_orders - LAG(late_orders) OVER (ORDER BY order_month))::NUMERIC /
		NULLIF(LAG(late_orders) OVER (ORDER BY order_month), 0)) * 100, 2) AS mom_growth_percentage
FROM MonthlyLate
ORDER BY order_month;

--Pesanan dengan durasi pengiriman terlama di setiap negara

WITH RankedDeliveries AS (
	SELECT
		c.customer_country,
		o.order_id,
		s.days_real,
		ROW_NUMBER() OVER(PARTITION BY c.customer_country ORDER BY s.days_real DESC) AS rank
	FROM public.shippings s
	JOIN public.orders o ON s.order_id = o.order_id
	JOIN public.customers c ON o.customer_id = c.customer_id
)
SELECT customer_country, order_id, days_real
FROM RankedDeliveries
WHERE rank = 1;

--Departemen barang apa yang produksinya paling sering menyebabkan keterlambatan logistik?

SELECT 
	d.department_name,
	COUNT(s.order_id) AS total_shipments,
	SUM(CASE WHEN s.late_risk = TRUE THEN 1 ELSE 0 END) AS late_shipments,
	ROUND(SUM(CASE WHEN s.late_risk = TRUE THEN 1 ELSE 0 END)::NUMERIC / COUNT(s.order_id) * 100, 2) AS late_percentage
FROM public.shippings s
JOIN public.order_items oi ON s.order_id = oi.order_id
JOIN public.products p ON oi.product_id = p.product_id
JOIN public.categories c ON p.category_id = c.category_id
JOIN public.departments d ON c.department_id = d.department_id
GROUP BY d.department_name
ORDER BY late_percentage DESC;

--Identifikasi pelanggan yang mengalami pengalaman buruk (pengiriman terlambat) pada pesanan pertama mereka

WITH FirstOrders AS (
	SELECT
		customer_id,
		order_id,
		ROW_NUMBER() OVER(PARTITION BY customer_id ORDER BY order_date ASC) AS order_sequence
	FROM public.orders
)
SELECT
	fo.customer_id,
	fo.order_id,
	s.delivery_status
FROM FirstOrders fo
JOIN public.shippings s ON fo.order_id = s.order_id
WHERE fo.order_sequence = 1 AND s.late_risk = TRUE;

--Berapa proporsi pesanan yang dibatalkan (CANCELED) khusus pada pesanan yang sudah terdeteksi berisiko terlambat?

SELECT
	COUNT(o.order_id) AS total_late_risk_orders,
	SUM(CASE WHEN o.order_status = 'CANCELED' THEN 1 ELSE 0 END) AS canceled_orders,
	ROUND(SUM(CASE WHEN o.order_status = 'CANCELED' THEN 1 ELSE 0 END)::NUMERIC / COUNT(o.order_id) * 100, 2) AS cancellation_rate
FROM public.orders o
JOIN public.shippings s ON o.order_id = s.order_id
WHERE s.late_risk = TRUE;

--Cari pelanggan yang mengalami pengiriman terlambat lebih dari 2 kali secara berurutan

WITH CustomerDeliveryHistory AS (
	SELECT
		o.customer_id,
		o.order_id,
		o.order_date,
		s.late_risk,
		LEAD(s.late_risk, 1) OVER (PARTITION BY o.customer_id ORDER BY o.order_date) AS next_order_late
	FROM public.orders o
	JOIN public.shippings s ON o.order_id = s.order_id
)
SELECT DISTINCT customer_id
FROM CustomerDeliveryHistory
WHERE late_risk = TRUE AND next_order_late = TRUE;

--Cari pengiriman yang memakan waktu lebih dari rata-rata PLUS rata-rata batas toleransi 3 hari

WITH Baseline AS (
    SELECT AVG(days_real) AS avg_all_shipping
    FROM public.shippings
)
SELECT 
    s.order_id,
    s.days_real,
    b.avg_all_shipping
FROM public.shippings s
CROSS JOIN Baseline b
WHERE s.days_real > (b.avg_all_shipping + 3)
ORDER BY s.days_real DESC;

--Hitung rata-rata keuntungan (Net Profit) per pesanan antara pesanan yang tepat waktu vs terlambat

SELECT 
    CASE WHEN s.late_risk = TRUE THEN 'Terlambat' ELSE 'Tepat Waktu' END AS logistik_status,
    COUNT(DISTINCT o.order_id) AS total_transaksi,
    ROUND(AVG(oi.net_profit), 2) AS rata_rata_profit_per_order
FROM public.orders o
JOIN public.shippings s ON o.order_id = s.order_id
JOIN public.order_items oi ON o.order_id = oi.order_id
GROUP BY CASE WHEN s.late_risk = TRUE THEN 'Terlambat' ELSE 'Tepat Waktu' END;

--Produk mana (Top 10) yang menghasilkan pendapatan (Sales) tertinggi, tetapi profitnya (Net Profit) paling rendah atau bahkan minus?

SELECT 
    p.product_name,
    SUM(oi.sales_raw) AS total_revenue,
    SUM(oi.net_profit) AS total_profit,
    ROUND((SUM(oi.net_profit) / NULLIF(SUM(oi.sales_raw), 0)) * 100, 2) AS profit_margin_percentage
FROM public.order_items oi
JOIN public.products p ON oi.product_id = p.product_id
GROUP BY p.product_name
ORDER BY total_revenue DESC, total_profit ASC
LIMIT 10;

--Siapa saja pelanggan (Top 20%) yang menyumbang 80% dari total pendapatan perusahaan?

WITH CustomerRevenue AS (
    SELECT 
        o.customer_id,
        c.customer_fname,
        SUM(oi.sales_raw) AS total_spent
    FROM public.orders o
    JOIN public.order_items oi ON o.order_id = oi.order_id
    JOIN public.customers c ON o.customer_id = c.customer_id
    GROUP BY o.customer_id, c.customer_fname
),
CumulativeRevenue AS (
    SELECT 
        customer_id,
        customer_fname,
        total_spent,
        SUM(total_spent) OVER (ORDER BY total_spent DESC) AS running_total,
        SUM(total_spent) OVER () AS global_total
    FROM CustomerRevenue
)
SELECT 
    customer_id,
    customer_fname,
    total_spent,
    ROUND((running_total / global_total) * 100, 2) AS cumulative_percentage
FROM CumulativeRevenue
WHERE (running_total / global_total) <= 0.80;

--Hitung Moving Average (Rata-rata Bergerak) pendapatan selama 30 hari terakhir untuk melihat tren penjualan yang dihaluskan (smoothed trend).

WITH DailySales AS (
    SELECT 
        CAST(order_date AS DATE) AS sale_date,
        SUM(oi.sales_raw) AS daily_revenue
    FROM public.orders o
    JOIN public.order_items oi ON o.order_id = oi.order_id
    GROUP BY CAST(order_date AS DATE)
)
SELECT 
    sale_date,
    daily_revenue,
    ROUND(AVG(daily_revenue) OVER(
        ORDER BY sale_date 
        ROWS BETWEEN 29 PRECEDING AND CURRENT ROW
    ), 2) AS moving_avg_30_days
FROM DailySales
ORDER BY sale_date;

--RFM Analysis (Recency, Frequency, Monetary) Preparation.

WITH ReferenceDate AS (
    SELECT MAX(order_date) AS max_date FROM public.orders
)
SELECT 
    o.customer_id,
    EXTRACT(DAY FROM (r.max_date - MAX(o.order_date))) AS recency_days,
    COUNT(DISTINCT o.order_id) AS frequency_orders,
    SUM(oi.sales_raw) AS monetary_value
FROM public.orders o
JOIN public.order_items oi ON o.order_id = oi.order_id
CROSS JOIN ReferenceDate r
GROUP BY o.customer_id, r.max_date
ORDER BY monetary_value DESC
LIMIT 20;

--Apakah memberikan diskon lebih besar selalu menghasilkan kuantitas penjualan yang lebih banyak?

WITH DiscountBins AS (
    SELECT 
        CASE 
            WHEN discount = 0 THEN '0% No Discount'
            WHEN discount > 0 AND discount <= 50 THEN '1-50 (Low)'
            WHEN discount > 50 AND discount <= 150 THEN '51-150 (Medium)'
            ELSE '150+ (High)'
        END AS discount_tier,
        quantity,
        net_profit
    FROM public.order_items
)
SELECT 
    discount_tier,
    SUM(quantity) AS total_items_sold,
    ROUND(AVG(net_profit), 2) AS avg_profit_per_item
FROM DiscountBins
GROUP BY discount_tier
ORDER BY total_items_sold DESC;

--Kategori produk apa yang memiliki rata-rata kuantitas penjualan terendah dalam 6 bulan terakhir?

SELECT 
    c.category_name,
    SUM(oi.quantity) AS total_quantity_sold,
    COUNT(DISTINCT o.order_id) AS total_transactions
FROM public.order_items oi
JOIN public.products p ON oi.product_id = p.product_id
JOIN public.categories c ON p.category_id = c.category_id
JOIN public.orders o ON oi.order_id = o.order_id
WHERE o.order_date >= (SELECT MAX(order_date) - INTERVAL '6 months' FROM public.orders)
GROUP BY c.category_name
ORDER BY total_quantity_sold ASC
LIMIT 10;

--Bagaimana pertumbuhan pendapatan tahun ini dibandingkan tahun sebelumnya di bulan yang sama?

WITH MonthlySales AS (
    SELECT 
        EXTRACT(YEAR FROM order_date) AS sales_year,
        EXTRACT(MONTH FROM order_date) AS sales_month,
        SUM(sales_raw) AS total_sales
    FROM public.orders o
    JOIN public.order_items oi ON o.order_id = oi.order_id
    GROUP BY EXTRACT(YEAR FROM order_date), EXTRACT(MONTH FROM order_date)
)
SELECT 
    sales_year,
    sales_month,
    total_sales,
    LAG(total_sales) OVER (PARTITION BY sales_month ORDER BY sales_year) AS prev_year_sales,
    ROUND(((total_sales - LAG(total_sales) OVER (PARTITION BY sales_month ORDER BY sales_year)) / 
          NULLIF(LAG(total_sales) OVER (PARTITION BY sales_month ORDER BY sales_year), 0)) * 100, 2) AS yoy_growth_percentage
FROM MonthlySales
ORDER BY sales_month, sales_year;

--Market Basket Analysis Sederhana: Berapa banyak pelanggan yang membeli produk dari lebih dari 3 departemen yang berbeda?

SELECT 
    o.customer_id,
    c.customer_fname,
    COUNT(DISTINCT d.department_id) AS distinct_departments_bought
FROM public.orders o
JOIN public.order_items oi ON o.order_id = oi.order_id
JOIN public.products p ON oi.product_id = p.product_id
JOIN public.categories cat ON p.category_id = cat.category_id
JOIN public.departments d ON cat.department_id = d.department_id
JOIN public.customers c ON o.customer_id = c.customer_id
GROUP BY o.customer_id, c.customer_fname
HAVING COUNT(DISTINCT d.department_id) >= 3
ORDER BY distinct_departments_bought DESC;

--Hitung rata-rata nilai pesanan (Average Order Value / AOV) per tipe pembayaran (Payment Type).

SELECT 
    o.payment_type,
    COUNT(DISTINCT o.order_id) AS total_orders,
    SUM(oi.sales_raw) AS total_revenue,
    ROUND(SUM(oi.sales_raw) / COUNT(DISTINCT o.order_id), 2) AS average_order_value
FROM public.orders o
JOIN public.order_items oi ON o.order_id = oi.order_id
GROUP BY o.payment_type
ORDER BY average_order_value DESC;

--Tipe pembayaran (Payment Type) apa yang paling rentan digunakan untuk penipuan (SUSPECTED_FRAUD)?

SELECT 
    payment_type,
    COUNT(order_id) AS total_transactions,
    SUM(CASE WHEN order_status = 'SUSPECTED_FRAUD' THEN 1 ELSE 0 END) AS fraud_cases,
    ROUND((SUM(CASE WHEN order_status = 'SUSPECTED_FRAUD' THEN 1 ELSE 0 END)::NUMERIC / COUNT(order_id)) * 100, 2) AS fraud_rate_percentage
FROM public.orders
GROUP BY payment_type
ORDER BY fraud_rate_percentage DESC;

--Pelanggan mana saja yang memiliki lebih dari 1 transaksi yang ditandai sebagai SUSPECTED_FRAUD?

SELECT 
    c.customer_id,
    c.customer_fname,
    c.customer_lname,
    c.customer_city,
    COUNT(o.order_id) AS total_orders,
    SUM(CASE WHEN o.order_status = 'SUSPECTED_FRAUD' THEN 1 ELSE 0 END) AS fraud_attempts
FROM public.orders o
JOIN public.customers c ON o.customer_id = c.customer_id
GROUP BY c.customer_id, c.customer_fname, c.customer_lname, c.customer_city
HAVING SUM(CASE WHEN o.order_status = 'SUSPECTED_FRAUD' THEN 1 ELSE 0 END) > 1
ORDER BY fraud_attempts DESC;

--Wilayah (Region/City) mana yang menjadi "Hotspot" penipuan tertinggi?

SELECT 
    c.customer_country,
    c.customer_city,
    COUNT(o.order_id) AS total_orders,
    SUM(CASE WHEN o.order_status = 'SUSPECTED_FRAUD' THEN 1 ELSE 0 END) AS total_frauds
FROM public.orders o
JOIN public.customers c ON o.customer_id = c.customer_id
GROUP BY c.customer_country, c.customer_city
HAVING COUNT(o.order_id) > 50 
ORDER BY total_frauds DESC
LIMIT 10;

--Apakah transaksi penipuan lebih sering terjadi di akhir pekan (Weekend)?

WITH DayOfWeekStats AS (
    SELECT 
        EXTRACT(ISODOW FROM order_date) AS day_of_week,
        order_status
    FROM public.orders
)
SELECT 
    CASE 
        WHEN day_of_week IN (6, 7) THEN 'Weekend'
        ELSE 'Weekday'
    END AS day_type,
    COUNT(*) AS total_transactions,
    SUM(CASE WHEN order_status = 'SUSPECTED_FRAUD' THEN 1 ELSE 0 END) AS fraud_cases,
    ROUND((SUM(CASE WHEN order_status = 'SUSPECTED_FRAUD' THEN 1 ELSE 0 END)::NUMERIC / COUNT(*)) * 100, 2) AS fraud_rate
FROM DayOfWeekStats
GROUP BY CASE WHEN day_of_week IN (6, 7) THEN 'Weekend' ELSE 'Weekday' END;

--Hitung "True Profitability" per Segmen Pelanggan setelah mengabaikan transaksi Fraud dan Canceled.

SELECT 
    c.customer_segment,
    SUM(oi.sales_raw) AS gross_revenue,
    SUM(CASE WHEN o.order_status NOT IN ('SUSPECTED_FRAUD', 'CANCELED') THEN oi.net_profit ELSE 0 END) AS true_net_profit
FROM public.orders o
JOIN public.customers c ON o.customer_id = c.customer_id
JOIN public.order_items oi ON o.order_id = oi.order_id
GROUP BY c.customer_segment
ORDER BY true_net_profit DESC;

--Kapan sebagian besar pelanggan kita melakukan pembelian pertama mereka?

WITH FirstPurchase AS (
    SELECT 
        customer_id,
        MIN(CAST(order_date AS DATE)) AS first_order_date
    FROM public.orders
    GROUP BY customer_id
)
SELECT 
    TO_CHAR(first_order_date, 'YYYY-MM') AS acquisition_month,
    COUNT(customer_id) AS new_customers_acquired
FROM FirstPurchase
GROUP BY TO_CHAR(first_order_date, 'YYYY-MM')
ORDER BY acquisition_month;

--Berapa rata-rata jarak hari antara pembelian pertama dan kedua dari pelanggan yang melakukan repeat order?

WITH OrderSequences AS (
    SELECT 
        customer_id,
        order_date,
        ROW_NUMBER() OVER(PARTITION BY customer_id ORDER BY order_date) as order_seq,
        LEAD(order_date) OVER(PARTITION BY customer_id ORDER BY order_date) as next_order_date
    FROM public.orders
)
SELECT 
    ROUND(AVG(EXTRACT(EPOCH FROM (next_order_date - order_date))/86400), 2) AS avg_days_between_first_and_second_order
FROM OrderSequences
WHERE order_seq = 1 AND next_order_date IS NOT NULL;

--Siapa pelanggan VIP (Top 100 Spender) yang paling sering mengalami keterlambatan pengiriman?

WITH VIPCustomers AS (
    SELECT 
        o.customer_id,
        SUM(oi.sales_raw) AS total_spent
    FROM public.orders o
    JOIN public.order_items oi ON o.order_id = oi.order_id
    GROUP BY o.customer_id
    ORDER BY total_spent DESC
    LIMIT 100
)
SELECT 
    v.customer_id,
    c.customer_fname,
    v.total_spent,
    COUNT(s.order_id) AS total_orders,
    SUM(CASE WHEN s.late_risk = TRUE THEN 1 ELSE 0 END) AS late_deliveries,
    ROUND((SUM(CASE WHEN s.late_risk = TRUE THEN 1 ELSE 0 END)::NUMERIC / COUNT(s.order_id)) * 100, 2) AS late_ratio
FROM VIPCustomers v
JOIN public.customers c ON v.customer_id = c.customer_id
JOIN public.orders o ON v.customer_id = o.customer_id
JOIN public.shippings s ON o.order_id = s.order_id
GROUP BY v.customer_id, c.customer_fname, v.total_spent
ORDER BY late_deliveries DESC;

