COPY staging_supply_chain
FROM 'C:\Data Supply\DataCoSupplyChainDataset.csv'
DELIMITER ','
CSV HEADER
ENCODING 'LATIN1';


INSERT INTO departments (department_id, department_name)
SELECT DISTINCT department_id, department_name
FROM staging_supply_chain
WHERE department_id IS NOT NULL;

INSERT INTO categories (category_id, department_id, category_name)
SELECT DISTINCT category_id, department_id, category_name
FROM staging_supply_chain
WHERE category_id IS NOT NULL;

INSERT INTO products (product_id, category_id, product_name, product_price)
SELECT DISTINCT product_card_id, category_id, product_name, product_price
FROM staging_supply_chain
WHERE category_id IS NOT NULL;

INSERT INTO customers (customer_id, customer_fname, customer_lname, customer_segment, customer_city, customer_state, customer_country)
SELECT DISTINCT customer_id, customer_fname, customer_lname, customer_segment, customer_city, customer_state, customer_country
FROM staging_supply_chain
WHERE customer_id IS NOT NULL;

INSERT INTO orders (order_id, customer_id, order_date, order_status, payment_type)
SELECT DISTINCT 
    order_id, 
    customer_id, 
    CAST(TO_TIMESTAMP(order_date, 'MM/DD/YYYY HH24:MI') AS TIMESTAMP),
    order_status, 
    type 
FROM staging_supply_chain 
WHERE order_id IS NOT NULL;

INSERT INTO order_items (order_item_id, order_id, product_id, quantity, sales_raw, discount, net_profit)
SELECT DISTINCT order_item_id, order_id, product_card_id, order_item_quantity, sales, order_item_discount, order_profit_per_order
FROM staging_supply_chain
WHERE order_item_id IS NOT NULL;

INSERT INTO shippings (order_id, delivery_status, days_real, days_scheduled, late_risk)
SELECT DISTINCT 
    order_id, 
    delivery_status, 
    days_for_shipping_real, 
    days_for_shipment_scheduled, 
    CASE WHEN late_delivery_risk = 1 THEN TRUE ELSE FALSE END AS late_risk
FROM staging_supply_chain 
WHERE order_id IS NOT NULL;
