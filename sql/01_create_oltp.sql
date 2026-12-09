-- ============================================================================
-- 01_create_oltp.sql
-- Normalized OLTP Schema Creation & Silver Layer CSV Ingestion (Bike Store)
-- ============================================================================

DROP SCHEMA IF EXISTS oltp CASCADE;
CREATE SCHEMA oltp;

-- ----------------------------------------------------------------------------
-- 1. Master / Reference Tables (No Foreign Key Dependencies)
-- ----------------------------------------------------------------------------

CREATE TABLE oltp.brands (
    brand_id   INT PRIMARY KEY,
    brand_name VARCHAR(255) NOT NULL
);

CREATE TABLE oltp.categories (
    category_id   INT PRIMARY KEY,
    category_name VARCHAR(255) NOT NULL
);

CREATE TABLE oltp.stores (
    store_id   INT PRIMARY KEY,
    store_name VARCHAR(255) NOT NULL,
    phone      VARCHAR(25),
    email      VARCHAR(255),
    street     VARCHAR(255),
    city       VARCHAR(255),
    state      VARCHAR(10),
    zip_code   INT
);

CREATE TABLE oltp.customers (
    customer_id INT PRIMARY KEY,
    first_name  VARCHAR(255) NOT NULL,
    last_name   VARCHAR(255) NOT NULL,
    phone       VARCHAR(25),
    email       VARCHAR(255) NOT NULL,
    street      VARCHAR(255),
    city        VARCHAR(255),
    state       VARCHAR(10),
    zip_code    INT
);

-- ----------------------------------------------------------------------------
-- 2. Dependent Entities (Staffs & Products)
-- ----------------------------------------------------------------------------

CREATE TABLE oltp.staffs (
    staff_id   INT PRIMARY KEY,
    first_name VARCHAR(50) NOT NULL,
    last_name  VARCHAR(50) NOT NULL,
    email      VARCHAR(255) NOT NULL UNIQUE,
    phone      VARCHAR(25),
    active     SMALLINT NOT NULL,
    store_id   INT NOT NULL REFERENCES oltp.stores(store_id),
    manager_id INT REFERENCES oltp.staffs(staff_id)
);

CREATE TABLE oltp.products (
    product_id        INT PRIMARY KEY,
    product_full_name VARCHAR(255) NOT NULL,
    model_name        VARCHAR(255) NOT NULL,
    brand_id          INT NOT NULL REFERENCES oltp.brands(brand_id),
    category_id       INT NOT NULL REFERENCES oltp.categories(category_id),
    model_year        SMALLINT NOT NULL,
    list_price        NUMERIC(10, 2) NOT NULL
);

-- ----------------------------------------------------------------------------
-- 3. Transactional & Inventory Tables (Orders, Order Items & Stocks)
-- ----------------------------------------------------------------------------

CREATE TABLE oltp.orders (
    order_id      INT PRIMARY KEY,
    customer_id   INT NOT NULL REFERENCES oltp.customers(customer_id),
    order_status  SMALLINT NOT NULL,
    order_date    DATE NOT NULL,
    required_date DATE NOT NULL,
    shipped_date  DATE,
    store_id      INT NOT NULL REFERENCES oltp.stores(store_id),
    staff_id      INT NOT NULL REFERENCES oltp.staffs(staff_id)
);

CREATE TABLE oltp.order_items (
    order_id   INT NOT NULL REFERENCES oltp.orders(order_id),
    item_id    INT NOT NULL,
    product_id INT NOT NULL REFERENCES oltp.products(product_id),
    quantity   INT NOT NULL CHECK (quantity > 0),
    list_price NUMERIC(10, 2) NOT NULL,
    discount   NUMERIC(4, 2) NOT NULL DEFAULT 0,
    PRIMARY KEY (order_id, item_id)
);

CREATE TABLE oltp.stocks (
    store_id   INT NOT NULL REFERENCES oltp.stores(store_id),
    product_id INT NOT NULL REFERENCES oltp.products(product_id),
    quantity   INT NOT NULL DEFAULT 0,
    PRIMARY KEY (store_id, product_id)
);

-- ----------------------------------------------------------------------------
-- 4. Bulk Load from Silver Layer (/data/silver/*.csv)
-- ----------------------------------------------------------------------------

COPY oltp.brands (brand_id, brand_name)
FROM '/data/silver/brands.csv'
WITH (FORMAT csv, HEADER true, NULL '');

COPY oltp.categories (category_id, category_name)
FROM '/data/silver/categories.csv'
WITH (FORMAT csv, HEADER true, NULL '');

COPY oltp.stores (store_id, store_name, phone, email, street, city, state, zip_code)
FROM '/data/silver/stores.csv'
WITH (FORMAT csv, HEADER true, NULL '');

COPY oltp.customers (customer_id, first_name, last_name, phone, email, street, city, state, zip_code)
FROM '/data/silver/customers.csv'
WITH (FORMAT csv, HEADER true, NULL '');

COPY oltp.staffs (staff_id, first_name, last_name, email, phone, active, store_id, manager_id)
FROM '/data/silver/staffs.csv'
WITH (FORMAT csv, HEADER true, NULL '');

COPY oltp.products (product_id, product_full_name, model_name, brand_id, category_id, model_year, list_price)
FROM '/data/silver/products.csv'
WITH (FORMAT csv, HEADER true, NULL '');

COPY oltp.orders (order_id, customer_id, order_status, order_date, required_date, shipped_date, store_id, staff_id)
FROM '/data/silver/orders.csv'
WITH (FORMAT csv, HEADER true, NULL '');

COPY oltp.order_items (order_id, item_id, product_id, quantity, list_price, discount)
FROM '/data/silver/order_items.csv'
WITH (FORMAT csv, HEADER true, NULL '');

COPY oltp.stocks (store_id, product_id, quantity)
FROM '/data/silver/stocks.csv'
WITH (FORMAT csv, HEADER true, NULL '');

-- ----------------------------------------------------------------------------
-- 5. Post-Load Verification (Row Counts & Financial Reconciliation)
-- ----------------------------------------------------------------------------

SELECT 'brands'      AS table_name, COUNT(*) AS row_count FROM oltp.brands
UNION ALL SELECT 'categories',  COUNT(*) FROM oltp.categories
UNION ALL SELECT 'stores',      COUNT(*) FROM oltp.stores
UNION ALL SELECT 'customers',   COUNT(*) FROM oltp.customers
UNION ALL SELECT 'staffs',      COUNT(*) FROM oltp.staffs
UNION ALL SELECT 'products',    COUNT(*) FROM oltp.products
UNION ALL SELECT 'orders',      COUNT(*) FROM oltp.orders
UNION ALL SELECT 'order_items', COUNT(*) FROM oltp.order_items
UNION ALL SELECT 'stocks',      COUNT(*) FROM oltp.stocks
ORDER BY table_name;

SELECT
    SUM(quantity) AS total_units_sold,
    ROUND(SUM(quantity * list_price * (1 - discount)), 2) AS net_revenue
FROM oltp.order_items;