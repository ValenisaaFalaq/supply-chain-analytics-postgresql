-- Data Cleaning & Data Quality

SELECT COUNT(*) 
FROM order_items 
WHERE quantity <= 0;
-- Data output 0

SELECT order_item_id, sales_raw, discount, net_profit
FROM order_items
WHERE discount > sales_raw;
-- Data Output 0 row

SELECT COUNT(oi.order_item_id) AS orphaned_items
FROM order_items oi
LEFT JOIN orders o ON oi.order_id = o.order_id
WHERE o.order_id IS NULL;
-- Data Output 0 

SELECT
	SUM(CASE WHEN order_status IS NULL THEN 1 ELSE 0 END) as missing_order_status,
	SUM(CASE WHEN order_date IS NULL THEN 1 ELSE 0 END) as missing_order_date
FROM orders
-- Data Output 0

SELECT 
    SUM(CASE WHEN delivery_status IS NULL THEN 1 ELSE 0 END) as missing_delivery_status
FROM shippings;
-- Data Output 0