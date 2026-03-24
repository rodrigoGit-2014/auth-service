-- Multi-tenant migration: Add company_id to all existing tables
-- This script should be run AFTER the auth-service init.sql creates the companies table.
--
-- Steps:
-- 1. Ensure pgcrypto is available
-- 2. Create a default company for existing data
-- 3. Add company_id (nullable) to all tables
-- 4. Backfill existing data with the default company
-- 5. Alter columns to NOT NULL
-- 6. Create indexes
-- 7. Recreate materialized views with company_id

CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- ============================================================
-- Step 1: Create default company for existing data
-- ============================================================
INSERT INTO companies (id, name, slug, plan, is_active)
VALUES (
    '00000000-0000-0000-0000-000000000001',
    'Empresa Default',
    'empresa-default',
    'free',
    TRUE
)
ON CONFLICT (slug) DO NOTHING;

-- ============================================================
-- Step 2: Add company_id to tickets
-- ============================================================
ALTER TABLE tickets ADD COLUMN IF NOT EXISTS company_id UUID;
UPDATE tickets SET company_id = '00000000-0000-0000-0000-000000000001' WHERE company_id IS NULL;
ALTER TABLE tickets ALTER COLUMN company_id SET NOT NULL;
CREATE INDEX IF NOT EXISTS idx_tickets_company_id ON tickets(company_id);
CREATE INDEX IF NOT EXISTS idx_tickets_company_fecha ON tickets(company_id, fecha);

-- ============================================================
-- Step 3: Add company_id to jobs
-- ============================================================
ALTER TABLE jobs ADD COLUMN IF NOT EXISTS company_id UUID;
UPDATE jobs SET company_id = '00000000-0000-0000-0000-000000000001' WHERE company_id IS NULL;
ALTER TABLE jobs ALTER COLUMN company_id SET NOT NULL;
CREATE INDEX IF NOT EXISTS idx_jobs_company_id ON jobs(company_id);

-- ============================================================
-- Step 4: Add company_id to departamentos
-- ============================================================
ALTER TABLE departamentos ADD COLUMN IF NOT EXISTS company_id UUID;
UPDATE departamentos SET company_id = '00000000-0000-0000-0000-000000000001' WHERE company_id IS NULL;
ALTER TABLE departamentos ALTER COLUMN company_id SET NOT NULL;
CREATE INDEX IF NOT EXISTS idx_departamentos_company ON departamentos(company_id);

-- ============================================================
-- Step 5: Add company_id to secciones
-- ============================================================
ALTER TABLE secciones ADD COLUMN IF NOT EXISTS company_id UUID;
UPDATE secciones SET company_id = '00000000-0000-0000-0000-000000000001' WHERE company_id IS NULL;
ALTER TABLE secciones ALTER COLUMN company_id SET NOT NULL;
CREATE INDEX IF NOT EXISTS idx_secciones_company ON secciones(company_id);

-- ============================================================
-- Step 6: Add company_id to analysis_runs
-- ============================================================
ALTER TABLE analysis_runs ADD COLUMN IF NOT EXISTS company_id UUID;
UPDATE analysis_runs SET company_id = '00000000-0000-0000-0000-000000000001' WHERE company_id IS NULL;
ALTER TABLE analysis_runs ALTER COLUMN company_id SET NOT NULL;
CREATE INDEX IF NOT EXISTS idx_analysis_runs_company ON analysis_runs(company_id);
CREATE INDEX IF NOT EXISTS idx_analysis_runs_company_status ON analysis_runs(company_id, status);

-- ============================================================
-- Step 7: Recreate sales-insight-service materialized views with company_id
-- ============================================================

DROP MATERIALIZED VIEW IF EXISTS mv_daily_sales CASCADE;
DROP MATERIALIZED VIEW IF EXISTS mv_monthly_trend CASCADE;
DROP MATERIALIZED VIEW IF EXISTS mv_department_analytics CASCADE;
DROP MATERIALIZED VIEW IF EXISTS mv_section_analytics CASCADE;
DROP MATERIALIZED VIEW IF EXISTS mv_product_analytics CASCADE;
DROP MATERIALIZED VIEW IF EXISTS mv_customer_top CASCADE;

CREATE MATERIALIZED VIEW mv_daily_sales AS
SELECT
    company_id,
    fecha,
    SUM(precio_total) AS total_sales,
    COUNT(DISTINCT id_pedido) AS order_count,
    COUNT(DISTINCT id_cliente) AS client_count,
    COUNT(*) AS total_rows,
    AVG(precio_total) AS avg_order_value
FROM tickets
GROUP BY company_id, fecha
ORDER BY company_id, fecha;

CREATE UNIQUE INDEX idx_mv_daily_sales_company_fecha ON mv_daily_sales(company_id, fecha);

CREATE MATERIALIZED VIEW mv_monthly_trend AS
SELECT
    company_id,
    EXTRACT(YEAR FROM fecha)::INTEGER AS year,
    EXTRACT(MONTH FROM fecha)::INTEGER AS month,
    SUM(precio_total) AS total_sales,
    COUNT(DISTINCT id_pedido) AS order_count,
    COUNT(DISTINCT id_cliente) AS client_count,
    AVG(precio_total) AS avg_order_value
FROM tickets
GROUP BY company_id, year, month
ORDER BY company_id, year, month;

CREATE UNIQUE INDEX idx_mv_monthly_trend_company ON mv_monthly_trend(company_id, year, month);

CREATE MATERIALIZED VIEW mv_department_analytics AS
SELECT
    company_id,
    fecha,
    id_departamento,
    SUM(precio_total) AS total_sales,
    COUNT(DISTINCT id_pedido) AS order_count,
    COUNT(DISTINCT id_cliente) AS client_count,
    SUM(cantidad) AS total_quantity
FROM tickets
GROUP BY company_id, fecha, id_departamento
ORDER BY company_id, fecha, id_departamento;

CREATE UNIQUE INDEX idx_mv_dept_company ON mv_department_analytics(company_id, fecha, id_departamento);

CREATE MATERIALIZED VIEW mv_section_analytics AS
SELECT
    company_id,
    fecha,
    id_departamento,
    id_seccion,
    SUM(precio_total) AS total_sales,
    COUNT(DISTINCT id_pedido) AS order_count,
    COUNT(DISTINCT id_cliente) AS client_count,
    SUM(cantidad) AS total_quantity
FROM tickets
GROUP BY company_id, fecha, id_departamento, id_seccion
ORDER BY company_id, fecha, id_departamento, id_seccion;

CREATE UNIQUE INDEX idx_mv_section_company ON mv_section_analytics(company_id, fecha, id_departamento, id_seccion);

CREATE MATERIALIZED VIEW mv_product_analytics AS
SELECT
    company_id,
    fecha,
    id_producto,
    nombre_producto,
    SUM(cantidad) AS total_quantity,
    SUM(precio_total) AS total_revenue,
    COUNT(DISTINCT id_pedido) AS order_count,
    AVG(precio_unitario) AS avg_unit_price,
    MAX(precio_unitario) AS max_unit_price,
    MIN(precio_unitario) AS min_unit_price
FROM tickets
GROUP BY company_id, fecha, id_producto, nombre_producto
ORDER BY company_id, fecha, id_producto;

CREATE UNIQUE INDEX idx_mv_product_company ON mv_product_analytics(company_id, fecha, id_producto);

CREATE MATERIALIZED VIEW mv_customer_top AS
SELECT
    company_id,
    fecha,
    id_cliente,
    SUM(precio_total) AS total_spent,
    COUNT(DISTINCT id_pedido) AS order_count,
    SUM(cantidad) AS total_items_purchased,
    AVG(precio_total) AS avg_order_value
FROM tickets
GROUP BY company_id, fecha, id_cliente
ORDER BY company_id, fecha, id_cliente;

CREATE UNIQUE INDEX idx_mv_customer_company ON mv_customer_top(company_id, fecha, id_cliente);

-- Recreate refresh function
CREATE OR REPLACE FUNCTION refresh_all_materialized_views()
RETURNS void AS $$
BEGIN
    REFRESH MATERIALIZED VIEW CONCURRENTLY mv_daily_sales;
    REFRESH MATERIALIZED VIEW CONCURRENTLY mv_monthly_trend;
    REFRESH MATERIALIZED VIEW CONCURRENTLY mv_department_analytics;
    REFRESH MATERIALIZED VIEW CONCURRENTLY mv_section_analytics;
    REFRESH MATERIALIZED VIEW CONCURRENTLY mv_product_analytics;
    REFRESH MATERIALIZED VIEW CONCURRENTLY mv_customer_top;
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- Step 8: Recreate apriori-v2 materialized views with company_id
-- ============================================================

DROP MATERIALIZED VIEW IF EXISTS mv_transaction_summary CASCADE;
DROP MATERIALIZED VIEW IF EXISTS mv_top_products CASCADE;

CREATE MATERIALIZED VIEW mv_transaction_summary AS
SELECT
    company_id,
    fecha,
    id_departamento,
    id_seccion,
    COUNT(DISTINCT id_pedido) AS total_transactions,
    COUNT(DISTINCT id_producto) AS total_products,
    COUNT(id_producto)::FLOAT / NULLIF(COUNT(DISTINCT id_pedido), 0) AS avg_products_per_purchase
FROM tickets
GROUP BY company_id, fecha, id_departamento, id_seccion
WITH DATA;

CREATE UNIQUE INDEX idx_mv_txn_summary_company
    ON mv_transaction_summary(company_id, fecha, id_departamento, id_seccion);

CREATE MATERIALIZED VIEW mv_top_products AS
SELECT
    company_id,
    fecha,
    id_departamento,
    id_seccion,
    nombre_producto,
    COUNT(DISTINCT id_pedido) AS transaction_count
FROM tickets
GROUP BY company_id, fecha, id_departamento, id_seccion, nombre_producto
WITH DATA;

CREATE UNIQUE INDEX idx_mv_top_products_company
    ON mv_top_products(company_id, fecha, id_departamento, id_seccion, nombre_producto);

-- Update matview refresh trigger to include new views
CREATE OR REPLACE FUNCTION refresh_sales_matviews()
RETURNS TRIGGER AS $$
BEGIN
    REFRESH MATERIALIZED VIEW CONCURRENTLY mv_daily_sales;
    REFRESH MATERIALIZED VIEW CONCURRENTLY mv_monthly_trend;
    REFRESH MATERIALIZED VIEW CONCURRENTLY mv_department_analytics;
    REFRESH MATERIALIZED VIEW CONCURRENTLY mv_section_analytics;
    REFRESH MATERIALIZED VIEW CONCURRENTLY mv_product_analytics;
    REFRESH MATERIALIZED VIEW CONCURRENTLY mv_customer_top;
    RETURN NULL;
EXCEPTION WHEN OTHERS THEN
    REFRESH MATERIALIZED VIEW mv_daily_sales;
    REFRESH MATERIALIZED VIEW mv_monthly_trend;
    REFRESH MATERIALIZED VIEW mv_department_analytics;
    REFRESH MATERIALIZED VIEW mv_section_analytics;
    REFRESH MATERIALIZED VIEW mv_product_analytics;
    REFRESH MATERIALIZED VIEW mv_customer_top;
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

-- Grant permissions
GRANT SELECT ON mv_daily_sales TO PUBLIC;
GRANT SELECT ON mv_monthly_trend TO PUBLIC;
GRANT SELECT ON mv_department_analytics TO PUBLIC;
GRANT SELECT ON mv_section_analytics TO PUBLIC;
GRANT SELECT ON mv_product_analytics TO PUBLIC;
GRANT SELECT ON mv_customer_top TO PUBLIC;
GRANT SELECT ON mv_transaction_summary TO PUBLIC;
GRANT SELECT ON mv_top_products TO PUBLIC;
