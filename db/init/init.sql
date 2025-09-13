-- init.sql
-- ECOMMERCE DATABASE INIT
-- This script assumes POSTGRES_DB=ecommerce (set in compose).
-- It creates a dedicated schema and all required objects, plus seed data.

-- Create a dedicated schema
CREATE SCHEMA IF NOT EXISTS ecommerce;

-- =========================
-- Tables
-- =========================

-- Users
CREATE TABLE IF NOT EXISTS ecommerce.users (
    user_id       INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    full_name     TEXT        NOT NULL,
    email         TEXT        NOT NULL UNIQUE,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Categories (supports parent/child with self-reference)
CREATE TABLE IF NOT EXISTS ecommerce.categories (
    category_id INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name        TEXT NOT NULL UNIQUE,
    parent_id   INT  NULL REFERENCES ecommerce.categories(category_id) ON DELETE SET NULL
);

-- Products
CREATE TABLE IF NOT EXISTS ecommerce.products (
    product_id   INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    category_id  INT NOT NULL REFERENCES ecommerce.categories(category_id) ON DELETE RESTRICT,
    name         TEXT NOT NULL,
    sku          TEXT NOT NULL UNIQUE,
    price        NUMERIC(10,2) NOT NULL CHECK (price >= 0),
    stock_qty    INT NOT NULL DEFAULT 0 CHECK (stock_qty >= 0),
    created_at   TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Orders
CREATE TABLE IF NOT EXISTS ecommerce.orders (
    order_id    INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id     INT NOT NULL REFERENCES ecommerce.users(user_id) ON DELETE RESTRICT,
    status      TEXT NOT NULL DEFAULT 'PLACED' CHECK (status IN ('PLACED','PAID','SHIPPED','CANCELLED','REFUNDED')),
    ordered_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Order Items
CREATE TABLE IF NOT EXISTS ecommerce.order_items (
    order_item_id INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_id      INT NOT NULL REFERENCES ecommerce.orders(order_id)   ON DELETE CASCADE,
    product_id    INT NOT NULL REFERENCES ecommerce.products(product_id) ON DELETE RESTRICT,
    quantity      INT NOT NULL CHECK (quantity > 0),
    unit_price    NUMERIC(10,2) NOT NULL CHECK (unit_price >= 0)
);

-- =========================
-- Indexes (for typical lookups/joins)
-- =========================
CREATE INDEX IF NOT EXISTS idx_products_category_id ON ecommerce.products(category_id);
CREATE INDEX IF NOT EXISTS idx_orders_user_id       ON ecommerce.orders(user_id);
CREATE INDEX IF NOT EXISTS idx_items_order_id       ON ecommerce.order_items(order_id);
CREATE INDEX IF NOT EXISTS idx_items_product_id     ON ecommerce.order_items(product_id);

-- =========================
-- Seed Data (idempotent)
-- =========================

-- Users
INSERT INTO ecommerce.users (full_name, email)
VALUES
  ('Alice Johnson',  'alice@example.com'),
  ('Bob Singh',      'bob@example.com'),
  ('Clara Dsouza',   'clara@example.com')
ON CONFLICT (email) DO NOTHING;

-- Categories (top level)
INSERT INTO ecommerce.categories (name, parent_id)
VALUES
  ('Electronics', NULL),
  ('Computers',   NULL),
  ('Accessories', NULL)
ON CONFLICT (name) DO NOTHING;

-- Sub-categories (reference existing categories by name)
WITH cats AS (
  SELECT c1.category_id AS electronics_id,
         c2.category_id AS computers_id,
         c3.category_id AS accessories_id
  FROM ecommerce.categories c1
  JOIN ecommerce.categories c2 ON c2.name = 'Computers'
  JOIN ecommerce.categories c3 ON c3.name = 'Accessories'
  WHERE c1.name = 'Electronics'
)
INSERT INTO ecommerce.categories (name, parent_id)
SELECT 'Phones', electronics_id FROM cats
ON CONFLICT (name) DO NOTHING;

-- Products
WITH cat_ids AS (
  SELECT
    (SELECT category_id FROM ecommerce.categories WHERE name = 'Phones')      AS phones_id,
    (SELECT category_id FROM ecommerce.categories WHERE name = 'Computers')   AS computers_id,
    (SELECT category_id FROM ecommerce.categories WHERE name = 'Accessories') AS accessories_id
)
INSERT INTO ecommerce.products (category_id, name, sku, price, stock_qty)
SELECT phones_id,    'Pixel 9',         'SKU-PX9',  799.00,  25 FROM cat_ids UNION ALL
SELECT phones_id,    'iPhone 16',       'SKU-IP16', 999.00,  30 FROM cat_ids UNION ALL
SELECT computers_id, 'Ultrabook 14"',   'SKU-UB14', 1299.00, 15 FROM cat_ids UNION ALL
SELECT accessories_id,'Wireless Mouse', 'SKU-MSE1', 29.99,   200 FROM cat_ids
ON CONFLICT (sku) DO NOTHING;

-- Orders (deterministic by user email to avoid duplicates)
WITH u AS (
  SELECT
    (SELECT user_id FROM ecommerce.users WHERE email='alice@example.com') AS alice_id,
    (SELECT user_id FROM ecommerce.users WHERE email='bob@example.com')   AS bob_id
)
INSERT INTO ecommerce.orders (user_id, status, ordered_at)
SELECT alice_id, 'PAID',     NOW() - INTERVAL '2 days' FROM u
UNION ALL
SELECT bob_id,   'PLACED',   NOW() - INTERVAL '1 days' FROM u
ON CONFLICT DO NOTHING;

-- Order Items (resolve order ids by most recent orders for each user)
WITH
  u AS (
    SELECT
      (SELECT user_id FROM ecommerce.users WHERE email='alice@example.com') AS alice_id,
      (SELECT user_id FROM ecommerce.users WHERE email='bob@example.com')   AS bob_id
  ),
  o AS (
    SELECT
      (SELECT order_id FROM ecommerce.orders WHERE user_id = (SELECT alice_id FROM u) ORDER BY ordered_at DESC LIMIT 1) AS alice_order_id,
      (SELECT order_id FROM ecommerce.orders WHERE user_id = (SELECT bob_id   FROM u) ORDER BY ordered_at DESC LIMIT 1) AS bob_order_id
  ),
  p AS (
    SELECT
      (SELECT product_id FROM ecommerce.products WHERE sku='SKU-IP16') AS iphone_id,
      (SELECT product_id FROM ecommerce.products WHERE sku='SKU-PX9')  AS pixel_id,
      (SELECT product_id FROM ecommerce.products WHERE sku='SKU-MSE1') AS mouse_id
  )
-- Insert two items for Alice and one for Bob, deduping by unique combo
INSERT INTO ecommerce.order_items (order_id, product_id, quantity, unit_price)
SELECT alice_order_id, iphone_id, 1, (SELECT price FROM ecommerce.products WHERE product_id=iphone_id) FROM o, p
UNION ALL
SELECT alice_order_id, mouse_id,  2, (SELECT price FROM ecommerce.products WHERE product_id=mouse_id)  FROM o, p
UNION ALL
SELECT bob_order_id,   pixel_id,  1, (SELECT price FROM ecommerce.products WHERE product_id=pixel_id)  FROM o, p
ON CONFLICT DO NOTHING;

-- =========================
-- Helpful Views (optional)
-- =========================
CREATE OR REPLACE VIEW ecommerce.v_order_summary AS
SELECT
  o.order_id,
  u.full_name AS customer,
  o.status,
  o.ordered_at,
  SUM(oi.quantity * oi.unit_price) AS order_total
FROM ecommerce.orders o
JOIN ecommerce.users u       ON u.user_id = o.user_id
LEFT JOIN ecommerce.order_items oi ON oi.order_id = o.order_id
GROUP BY o.order_id, u.full_name, o.status, o.ordered_at;
