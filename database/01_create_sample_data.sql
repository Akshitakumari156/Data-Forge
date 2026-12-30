-- Run in the Neon SQL Editor. Creates six source tables with made-up sample data.
-- Safe to run again: existing tables and rows are left alone.
-- One employee per store and one item per order, so the dbt joins and
-- snapshots keep exactly one row per ID.

CREATE TABLE IF NOT EXISTS customers (
    customer_id INT PRIMARY KEY, first_name TEXT, last_name TEXT, email TEXT, phone TEXT,
    city TEXT, province TEXT, country TEXT,
    created_timestamp TIMESTAMP NOT NULL, updated_timestamp TIMESTAMP NOT NULL, is_active BOOLEAN);

CREATE TABLE IF NOT EXISTS stores (
    store_id INT PRIMARY KEY, store_name TEXT, city TEXT, province TEXT, country TEXT,
    created_timestamp TIMESTAMP NOT NULL, updated_timestamp TIMESTAMP NOT NULL, is_active BOOLEAN);

CREATE TABLE IF NOT EXISTS employees (
    employee_id INT PRIMARY KEY, store_id INT REFERENCES stores, first_name TEXT, last_name TEXT,
    email TEXT, job_title TEXT, salary NUMERIC(10,2),
    created_timestamp TIMESTAMP NOT NULL, updated_timestamp TIMESTAMP NOT NULL, is_active BOOLEAN);

CREATE TABLE IF NOT EXISTS products (
    product_id INT PRIMARY KEY, product_name TEXT, category TEXT, brand TEXT, price NUMERIC(10,2),
    created_timestamp TIMESTAMP NOT NULL, updated_timestamp TIMESTAMP NOT NULL, is_active BOOLEAN);

CREATE TABLE IF NOT EXISTS orders (
    order_id INT PRIMARY KEY, customer_id INT REFERENCES customers, store_id INT REFERENCES stores,
    order_timestamp TIMESTAMP, payment_method TEXT, order_status TEXT, total_amount NUMERIC(10,2),
    created_timestamp TIMESTAMP NOT NULL, updated_timestamp TIMESTAMP NOT NULL, is_active BOOLEAN);

CREATE TABLE IF NOT EXISTS order_items (
    order_item_id INT PRIMARY KEY, order_id INT REFERENCES orders, product_id INT REFERENCES products,
    quantity INT, unit_price NUMERIC(10,2), line_amount NUMERIC(10,2),
    created_timestamp TIMESTAMP NOT NULL, updated_timestamp TIMESTAMP NOT NULL, is_active BOOLEAN);

INSERT INTO customers
SELECT g, 'Customer' || g, 'Sample', 'customer' || g || '@example.com', '555-01' || lpad(g::text, 2, '0'),
       (ARRAY['Toronto','Vancouver','Montreal','Calgary'])[(g-1)%4+1],
       (ARRAY['ON','BC','QC','AB'])[(g-1)%4+1], 'Canada',
       TIMESTAMP '2026-01-01' + g * INTERVAL '1 hour', TIMESTAMP '2026-01-01' + g * INTERVAL '1 hour', TRUE
FROM generate_series(1, 20) g ON CONFLICT DO NOTHING;

INSERT INTO stores
SELECT g, 'Store ' || g,
       (ARRAY['Toronto','Vancouver','Montreal','Calgary','Ottawa'])[g],
       (ARRAY['ON','BC','QC','AB','ON'])[g], 'Canada',
       TIMESTAMP '2026-01-01' + g * INTERVAL '1 hour', TIMESTAMP '2026-01-01' + g * INTERVAL '1 hour', TRUE
FROM generate_series(1, 5) g ON CONFLICT DO NOTHING;

INSERT INTO employees
SELECT g, g, 'Employee' || g, 'Sample', 'employee' || g || '@example.com', 'Store Manager', 50000 + g * 1000,
       TIMESTAMP '2026-01-01' + g * INTERVAL '1 hour', TIMESTAMP '2026-01-01' + g * INTERVAL '1 hour', TRUE
FROM generate_series(1, 5) g ON CONFLICT DO NOTHING;

INSERT INTO products
SELECT g, 'Product ' || g,
       (ARRAY['Grocery','Electronics','Home'])[(g-1)%3+1],
       (ARRAY['Brand A','Brand B','Brand C','Brand D'])[(g-1)%4+1], g * 5 + 0.99,
       TIMESTAMP '2026-01-01' + g * INTERVAL '1 hour', TIMESTAMP '2026-01-01' + g * INTERVAL '1 hour', TRUE
FROM generate_series(1, 15) g ON CONFLICT DO NOTHING;

INSERT INTO orders
SELECT g, (g*7)%20+1, (g-1)%5+1, TIMESTAMP '2026-02-01' + g * INTERVAL '6 hours',
       (ARRAY['Credit Card','Debit Card','Cash'])[(g-1)%3+1],
       (ARRAY['Completed','Shipped','Pending'])[(g-1)%3+1],
       p.price * (g%4+1),
       TIMESTAMP '2026-02-01' + g * INTERVAL '6 hours', TIMESTAMP '2026-02-01' + g * INTERVAL '6 hours', TRUE
FROM generate_series(1, 100) g JOIN products p ON p.product_id = (g*4)%15+1 ON CONFLICT DO NOTHING;

INSERT INTO order_items
SELECT g, g, p.product_id, g%4+1, p.price, p.price * (g%4+1),
       TIMESTAMP '2026-02-01' + g * INTERVAL '6 hours', TIMESTAMP '2026-02-01' + g * INTERVAL '6 hours', TRUE
FROM generate_series(1, 100) g JOIN products p ON p.product_id = (g*4)%15+1 ON CONFLICT DO NOTHING;

-- Expected: customers 20, stores 5, employees 5, products 15, orders 100, order_items 100
SELECT 'customers' AS table_name, count(*) FROM customers
UNION ALL SELECT 'stores', count(*) FROM stores
UNION ALL SELECT 'employees', count(*) FROM employees
UNION ALL SELECT 'products', count(*) FROM products
UNION ALL SELECT 'orders', count(*) FROM orders
UNION ALL SELECT 'order_items', count(*) FROM order_items;
