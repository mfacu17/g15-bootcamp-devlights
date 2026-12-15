-- =============================================================================
-- Archivo: sql/02_create_dw.sql
-- Motor:   PostgreSQL 16
-- Dominio: Bike Store (esquema transaccional oltp -> esquema analítico dw)
-- Modelo:  Constelación de hechos (fact_sales + fact_inventory) con dimensiones
--          conformadas y claves naturales enteras como PK dimensional.
-- =============================================================================

BEGIN;

-- -----------------------------------------------------------------------------
-- 1. Idempotencia y creación del esquema analítico
-- -----------------------------------------------------------------------------
DROP SCHEMA IF EXISTS dw CASCADE;
CREATE SCHEMA dw;

-- -----------------------------------------------------------------------------
-- 2. Definición de tablas de dimensiones
-- -----------------------------------------------------------------------------

-- Dimensión calendario (2016-01-01 a 2018-12-31)
CREATE TABLE dw.dim_date (
    date_key        INT         PRIMARY KEY, -- YYYYMMDD
    full_date       DATE        NOT NULL UNIQUE,
    year            INT         NOT NULL,
    quarter         INT         NOT NULL,
    quarter_name    VARCHAR(2)  NOT NULL,
    month           INT         NOT NULL,
    month_name      VARCHAR(15) NOT NULL,
    month_short     VARCHAR(3)  NOT NULL,
    month_label     VARCHAR(20) NOT NULL,
    year_month      VARCHAR(7)  NOT NULL, -- YYYY-MM
    day_of_month    INT         NOT NULL,
    day_of_week     INT         NOT NULL, -- ISO 1 (Lunes) .. 7 (Domingo)
    day_name        VARCHAR(15) NOT NULL,
    is_weekend      BOOLEAN     NOT NULL
);

-- Dimensión producto desnormalizada (products + brands + categories)
CREATE TABLE dw.dim_product (
    product_id          INT             PRIMARY KEY,
    product_full_name   VARCHAR(255)    NOT NULL,
    model_name          VARCHAR(255),
    brand_id            INT             NOT NULL,
    brand_name          VARCHAR(255)    NOT NULL,
    category_id         INT             NOT NULL,
    category_name       VARCHAR(255)    NOT NULL,
    model_year          SMALLINT        NOT NULL,
    catalog_list_price  NUMERIC(10, 2)  NOT NULL
);

-- Dimensión cliente
CREATE TABLE dw.dim_customer (
    customer_id INT             PRIMARY KEY,
    first_name  VARCHAR(255)    NOT NULL,
    last_name   VARCHAR(255)    NOT NULL,
    full_name   VARCHAR(512)    NOT NULL,
    email       VARCHAR(255),
    phone       VARCHAR(25),
    street      VARCHAR(255),
    city        VARCHAR(255),
    state       VARCHAR(255),
    zip_code    VARCHAR(10)
);

-- Dimensión tienda
CREATE TABLE dw.dim_store (
    store_id    INT             PRIMARY KEY,
    store_name  VARCHAR(255)    NOT NULL,
    phone       VARCHAR(25),
    email       VARCHAR(255),
    street      VARCHAR(255),
    city        VARCHAR(255),
    state       VARCHAR(255),
    zip_code    VARCHAR(10)
);

-- Dimensión empleado con resolución de jerarquía (manager_name)
CREATE TABLE dw.dim_staff (
    staff_id        INT             PRIMARY KEY,
    first_name      VARCHAR(255)    NOT NULL,
    last_name       VARCHAR(255)    NOT NULL,
    full_name       VARCHAR(512)    NOT NULL,
    email           VARCHAR(255)    NOT NULL,
    phone           VARCHAR(25),
    active          SMALLINT        NOT NULL,
    is_active       BOOLEAN         NOT NULL,
    manager_id      INT,
    manager_name    VARCHAR(512)    NOT NULL
);

-- -----------------------------------------------------------------------------
-- 3. Definición de tablas de hechos
-- -----------------------------------------------------------------------------

-- Hechos de ventas a nivel de ítem de orden (order_id, item_id)
CREATE TABLE dw.fact_sales (
    sales_sk            BIGINT          GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    -- Claves foráneas a dimensiones
    order_date_key      INT             NOT NULL REFERENCES dw.dim_date(date_key),
    required_date_key   INT             NOT NULL REFERENCES dw.dim_date(date_key),
    shipped_date_key    INT             REFERENCES dw.dim_date(date_key),
    product_id          INT             NOT NULL REFERENCES dw.dim_product(product_id),
    customer_id         INT             NOT NULL REFERENCES dw.dim_customer(customer_id),
    store_id            INT             NOT NULL REFERENCES dw.dim_store(store_id),
    staff_id            INT             NOT NULL REFERENCES dw.dim_staff(staff_id),

    -- Dimensiones degeneradas y decodificación de estado
    order_id            INT             NOT NULL,
    item_id             INT             NOT NULL,
    order_status        SMALLINT        NOT NULL,
    order_status_label  VARCHAR(20)     NOT NULL,

    -- Métricas financieras aditivas por línea
    quantity            INT             NOT NULL,
    unit_list_price     NUMERIC(10, 2)  NOT NULL,
    discount_pct        NUMERIC(5, 4)   NOT NULL,
    gross_amount        NUMERIC(14, 2)  NOT NULL,
    discount_amount     NUMERIC(14, 2)  NOT NULL,
    net_amount          NUMERIC(14, 2)  NOT NULL,

    -- Métricas logísticas (nulas cuando shipped_date es NULL)
    days_to_ship        INT,
    delivery_delay_days INT,
    is_shipped_on_time  BOOLEAN,

    CONSTRAINT uq_fact_sales_order_item UNIQUE (order_id, item_id)
);

-- Hechos de inventario snapshot por tienda y producto (store_id, product_id)
CREATE TABLE dw.fact_inventory (
    inventory_sk            BIGINT          GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    -- Claves foráneas a dimensiones
    store_id                INT             NOT NULL REFERENCES dw.dim_store(store_id),
    product_id              INT             NOT NULL REFERENCES dw.dim_product(product_id),

    -- Métricas de stock y valuación de catálogo
    quantity_on_hand        INT             NOT NULL,
    estimated_retail_value  NUMERIC(14, 2)  NOT NULL,

    CONSTRAINT uq_fact_inventory_store_product UNIQUE (store_id, product_id)
);

-- -----------------------------------------------------------------------------
-- 4. Población de dimensiones desde oltp
-- -----------------------------------------------------------------------------

INSERT INTO dw.dim_date (
    date_key,
    full_date,
    year,
    quarter,
    quarter_name,
    month,
    month_name,
    month_short,
    year_month,
    day_of_month,
    day_of_week,
    day_name,
    is_weekend
)
SELECT
    TO_CHAR(d::DATE, 'YYYYMMDD')::INT       AS date_key,
    d::DATE                                 AS full_date,
    EXTRACT(YEAR FROM d)::INT               AS year,
    EXTRACT(QUARTER FROM d)::INT            AS quarter,
    'Q' || EXTRACT(QUARTER FROM d)::INT     AS quarter_name,
    EXTRACT(MONTH FROM d)::INT              AS month,
    TRIM(TO_CHAR(d, 'Month'))               AS month_name,
    TO_CHAR(d, 'Mon')                       AS month_short,
    TO_CHAR(d, 'MM') || ' - ' || TRIM(TO_CHAR(d, 'Month'))  AS month_label,
    TO_CHAR(d, 'YYYY-MM')                   AS year_month,
    EXTRACT(DAY FROM d)::INT                AS day_of_month,
    EXTRACT(ISODOW FROM d)::INT             AS day_of_week,
    TRIM(TO_CHAR(d, 'Day'))                 AS day_name,
    EXTRACT(ISODOW FROM d)::INT IN (6, 7)   AS is_weekend
FROM generate_series(
    DATE '2016-01-01',
    DATE '2018-12-31',
    INTERVAL '1 day'
) AS d;

INSERT INTO dw.dim_product (
    product_id,
    product_full_name,
    model_name,
    brand_id,
    brand_name,
    category_id,
    category_name,
    model_year,
    catalog_list_price
)
SELECT
    p.product_id,
    p.product_full_name,
    p.model_name,
    p.brand_id,
    b.brand_name,
    p.category_id,
    c.category_name,
    p.model_year,
    p.list_price AS catalog_list_price
FROM oltp.products AS p
INNER JOIN oltp.brands AS b
    ON p.brand_id = b.brand_id
INNER JOIN oltp.categories AS c
    ON p.category_id = c.category_id;

INSERT INTO dw.dim_customer (
    customer_id,
    first_name,
    last_name,
    full_name,
    email,
    phone,
    street,
    city,
    state,
    zip_code
)
SELECT
    c.customer_id,
    c.first_name,
    c.last_name,
    c.first_name || ' ' || c.last_name AS full_name,
    c.email,
    c.phone,
    c.street,
    c.city,
    c.state,
    c.zip_code
FROM oltp.customers AS c;

INSERT INTO dw.dim_store (
    store_id,
    store_name,
    phone,
    email,
    street,
    city,
    state,
    zip_code
)
SELECT
    s.store_id,
    s.store_name,
    s.phone,
    s.email,
    s.street,
    s.city,
    s.state,
    s.zip_code
FROM oltp.stores AS s;

INSERT INTO dw.dim_staff (
    staff_id,
    first_name,
    last_name,
    full_name,
    email,
    phone,
    active,
    is_active,
    manager_id,
    manager_name
)
SELECT
    s.staff_id,
    s.first_name,
    s.last_name,
    s.first_name || ' ' || s.last_name                                       AS full_name,
    s.email,
    s.phone,
    s.active,
    (s.active = 1)                                                          AS is_active,
    s.manager_id,
    COALESCE(m.first_name || ' ' || m.last_name, 'General Manager')         AS manager_name
FROM oltp.staffs AS s
LEFT JOIN oltp.staffs AS m
    ON s.manager_id = m.staff_id;

-- -----------------------------------------------------------------------------
-- 5. Población de tablas de hechos desde oltp
-- -----------------------------------------------------------------------------

INSERT INTO dw.fact_sales (
    order_date_key,
    required_date_key,
    shipped_date_key,
    product_id,
    customer_id,
    store_id,
    staff_id,
    order_id,
    item_id,
    order_status,
    order_status_label,
    quantity,
    unit_list_price,
    discount_pct,
    gross_amount,
    discount_amount,
    net_amount,
    days_to_ship,
    delivery_delay_days,
    is_shipped_on_time
)
SELECT
    TO_CHAR(o.order_date, 'YYYYMMDD')::INT                                  AS order_date_key,
    TO_CHAR(o.required_date, 'YYYYMMDD')::INT                               AS required_date_key,
    CASE
        WHEN o.shipped_date IS NOT NULL
        THEN TO_CHAR(o.shipped_date, 'YYYYMMDD')::INT
    END                                                                     AS shipped_date_key,
    oi.product_id,
    o.customer_id,
    o.store_id,
    o.staff_id,
    oi.order_id,
    oi.item_id,
    o.order_status,
    CASE o.order_status
        WHEN 1 THEN 'Pending'
        WHEN 2 THEN 'Processing'
        WHEN 3 THEN 'Rejected'
        WHEN 4 THEN 'Completed'
        ELSE 'Unknown'
    END                                                                     AS order_status_label,
    oi.quantity,
    oi.list_price                                                           AS unit_list_price,
    oi.discount                                                             AS discount_pct,
    ROUND((oi.quantity * oi.list_price)::NUMERIC, 2)                        AS gross_amount,
    ROUND((oi.quantity * oi.list_price * oi.discount)::NUMERIC, 2)          AS discount_amount,
    ROUND((oi.quantity * oi.list_price * (1 - oi.discount))::NUMERIC, 2)    AS net_amount,
    CASE
        WHEN o.shipped_date IS NOT NULL
        THEN (o.shipped_date - o.order_date)::INT
    END                                                                     AS days_to_ship,
    CASE
        WHEN o.shipped_date IS NOT NULL
        THEN (o.shipped_date - o.required_date)::INT
    END                                                                     AS delivery_delay_days,
    CASE
        WHEN o.shipped_date IS NOT NULL
        THEN (o.shipped_date <= o.required_date)
    END                                                                     AS is_shipped_on_time
FROM oltp.order_items AS oi
INNER JOIN oltp.orders AS o
    ON oi.order_id = o.order_id;

INSERT INTO dw.fact_inventory (
    store_id,
    product_id,
    quantity_on_hand,
    estimated_retail_value
)
SELECT
    st.store_id,
    st.product_id,
    st.quantity                                                             AS quantity_on_hand,
    ROUND((st.quantity * dp.catalog_list_price)::NUMERIC, 2)                AS estimated_retail_value
FROM oltp.stocks AS st
INNER JOIN dw.dim_product AS dp
    ON st.product_id = dp.product_id;

-- -----------------------------------------------------------------------------
-- 6. Índices B-Tree para optimizar consultas analíticas y JOINs en Metabase
-- -----------------------------------------------------------------------------

-- Índices sobre FKs y atributo de estado en dw.fact_sales
CREATE INDEX idx_fact_sales_order_date_key    ON dw.fact_sales (order_date_key);
CREATE INDEX idx_fact_sales_required_date_key ON dw.fact_sales (required_date_key);
CREATE INDEX idx_fact_sales_shipped_date_key  ON dw.fact_sales (shipped_date_key);
CREATE INDEX idx_fact_sales_product_id        ON dw.fact_sales (product_id);
CREATE INDEX idx_fact_sales_customer_id       ON dw.fact_sales (customer_id);
CREATE INDEX idx_fact_sales_store_id          ON dw.fact_sales (store_id);
CREATE INDEX idx_fact_sales_staff_id          ON dw.fact_sales (staff_id);
CREATE INDEX idx_fact_sales_order_status_lbl  ON dw.fact_sales (order_status_label);

-- Índices sobre FKs en dw.fact_inventory
CREATE INDEX idx_fact_inventory_store_id      ON dw.fact_inventory (store_id);
CREATE INDEX idx_fact_inventory_product_id    ON dw.fact_inventory (product_id);

COMMIT;

-- -----------------------------------------------------------------------------
-- 7. Consultas de verificación y conciliación
-- -----------------------------------------------------------------------------

-- 7.1 Conteo de filas en las 7 tablas del esquema dw
SELECT 'dim_date'       AS table_name, COUNT(*) AS row_count FROM dw.dim_date
UNION ALL
SELECT 'dim_product'    AS table_name, COUNT(*) AS row_count FROM dw.dim_product
UNION ALL
SELECT 'dim_customer'   AS table_name, COUNT(*) AS row_count FROM dw.dim_customer
UNION ALL
SELECT 'dim_store'      AS table_name, COUNT(*) AS row_count FROM dw.dim_store
UNION ALL
SELECT 'dim_staff'      AS table_name, COUNT(*) AS row_count FROM dw.dim_staff
UNION ALL
SELECT 'fact_sales'     AS table_name, COUNT(*) AS row_count FROM dw.fact_sales
UNION ALL
SELECT 'fact_inventory' AS table_name, COUNT(*) AS row_count FROM dw.fact_inventory
ORDER BY table_name;

-- 7.2 Conciliación financiera de dw.fact_sales
SELECT
    COUNT(*)                AS total_line_items,
    COALESCE(SUM(quantity), 0)        AS total_units_sold,
    COALESCE(SUM(gross_amount), 0)    AS gross_revenue,
    COALESCE(SUM(discount_amount), 0) AS total_discounts,
    COALESCE(SUM(net_amount), 0)      AS net_revenue
FROM dw.fact_sales;