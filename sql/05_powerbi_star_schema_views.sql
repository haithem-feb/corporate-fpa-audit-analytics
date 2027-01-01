-- ============================================================================
-- 05_powerbi_star_schema_views.sql
-- Purpose: Clean Star Schema Views for Power BI (FP&A + Audit Command Center)
-- ============================================================================

-- 1. Dimension: Cost Centers
CREATE OR REPLACE VIEW vw_dim_cost_centers AS
SELECT
    cost_center_id,
    cost_center_name,
    division,
    owner_name
FROM cost_centers;

-- 2. Dimension: Chart of Accounts
CREATE OR REPLACE VIEW vw_dim_accounts AS
SELECT
    account_code,
    account_name,
    account_type,
    normal_balance,
    statement
FROM chart_of_accounts;

-- 3. Fact: Monthly P&L (Actual vs Budget)
CREATE OR REPLACE VIEW vw_fact_pnl_monthly AS
SELECT
    period_date,
    cost_center_id,
    account_code,
    account_type,
    actual_amount_dzd,
    budget_amount_dzd,
    variance_dzd,
    favorable_variance_dzd,
    variance_pct
FROM vw_pnl_actual_vs_budget;

-- 4. Fact: Audit Anomalies (Detailed Alerts for Drill-through)
CREATE OR REPLACE VIEW vw_fact_audit_anomalies AS
SELECT
    a.entry_id,
    a.posting_date,
    a.posting_timestamp,
    a.cost_center_id,
    a.account_code,
    a.created_by_user,
    a.anomaly_type,
    a.risk_level,
    a.amount_dzd,
    a.audit_note
FROM vw_audit_anomalies a;

-- One row per flagged entry: use it for totals (no double counting)
CREATE OR REPLACE VIEW vw_fact_flagged_entries AS
SELECT
    a.entry_id,
    MIN(a.posting_date)   AS posting_date,
    MIN(a.cost_center_id) AS cost_center_id,
    COUNT(*)              AS rules_triggered,
    MAX(t.entry_amount)   AS entry_amount_dzd
FROM vw_audit_anomalies a
JOIN (SELECT entry_id, SUM(debit_dzd) AS entry_amount
      FROM gl_entries_clean GROUP BY entry_id) t USING (entry_id)
GROUP BY a.entry_id;

-- 5. Summary KPI View: Cash Conversion Cycle (CCC)
CREATE OR REPLACE VIEW vw_kpi_ccc_summary AS
SELECT
    annual_revenue_dzd,
    annual_cogs_dzd,
    accounts_receivable_dzd,
    avg_inventory_dzd,
    accounts_payable_dzd,
    dso_days,
    dio_days,
    dpo_days,
    ccc_days
FROM vw_cash_conversion_cycle;

-- Verification: List all Power BI Views
SELECT table_name AS powerbi_view
FROM information_schema.views
WHERE table_schema = 'public'
  AND table_name LIKE 'vw_%'
ORDER BY table_name;