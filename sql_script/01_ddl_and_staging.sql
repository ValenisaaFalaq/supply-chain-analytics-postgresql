DROP TABLE IF EXISTS public.staging_supply_chain CASCADE;

CREATE TABLE staging_supply_chain (
    type VARCHAR(50),
    days_for_shipping_real INT,
    days_for_shipment_scheduled INT,
    benefit_per_order NUMERIC,
    sales_per_customer NUMERIC,
    delivery_status VARCHAR(50),
    late_delivery_risk INT,
    category_id INT,
    category_name VARCHAR(100),
    customer_city VARCHAR(100),
    customer_country VARCHAR(100),
    customer_email VARCHAR(100),
    customer_fname VARCHAR(100),
    customer_id INT,
    customer_lname VARCHAR(100),
    customer_password VARCHAR(100),
    customer_segment VARCHAR(50),
    customer_state VARCHAR(100),
    customer_street VARCHAR(255),
    customer_zipcode VARCHAR(50),
    department_id INT,
    department_name VARCHAR(100),
    latitude NUMERIC,
    longitude NUMERIC,
    market VARCHAR(50),
    order_city VARCHAR(100),
    order_country VARCHAR(100),
    order_customer_id INT,
    order_date VARCHAR(100), 
    order_id INT,
    order_item_cardprod_id INT,
    order_item_discount NUMERIC,
    order_item_discount_rate NUMERIC,
    order_item_id INT,
    order_item_product_price NUMERIC,
    order_item_profit_ratio NUMERIC,
    order_item_quantity INT,
    sales NUMERIC,
    order_item_total NUMERIC,
    order_profit_per_order NUMERIC,
    order_region VARCHAR(100),
    order_state VARCHAR(100),
    order_status VARCHAR(50),
    order_zipcode VARCHAR(50),
    product_card_id INT,
    product_category_id INT,
    product_description TEXT,
    product_image VARCHAR(255),
    product_name VARCHAR(255),
    product_price NUMERIC,
    product_status INT,
    shipping_date VARCHAR(100),  
    shipping_mode VARCHAR(50)
);

CREATE TABLE departments (
    department_id INT PRIMARY KEY,
    department_name VARCHAR(100) NOT NULL
);

CREATE TABLE categories (
    category_id INT PRIMARY KEY,
    department_id INT REFERENCES departments(department_id),
    category_name VARCHAR(100) NOT NULL
);

CREATE TABLE products (
    product_id INT PRIMARY KEY,
    category_id INT REFERENCES categories(category_id),
    product_name VARCHAR(255) NOT NULL,
    product_price NUMERIC(10, 2) NOT NULL
);

CREATE TABLE customers (
    customer_id INT PRIMARY KEY,
    customer_fname VARCHAR(100),
    customer_lname VARCHAR(100),
    customer_segment VARCHAR(50),
    customer_city VARCHAR(100),
    customer_state VARCHAR(100),
    customer_country VARCHAR(100)
);

CREATE TABLE orders (
	order_id INT PRIMARY KEY,
	customer_id INT REFERENCES customers(customer_id),
	order_date TIMESTAMP NOT NULL,
	order_status VARCHAR(50) NOT NULL,
	payment_type VARCHAR(50) NOT NULL
);

CREATE TABLE order_items (
	order_item_id INT PRIMARY KEY,
	order_id INT REFERENCES orders(order_id),
	product_id INT REFERENCES products(product_id),
	quantity INT NOT NULL,
	sales_raw NUMERIC(10,2),
	discount NUMERIC(10,2),
	net_profit NUMERIC(10,2)
);

CREATE TABLE shippings (
	shipping_id SERIAL PRIMARY KEY,
	order_id INT REFERENCES orders(order_id),
	delivery_status VARCHAR(50),
	days_real INT,
	days_scheduled INT,
	late_risk BOOLEAN
);