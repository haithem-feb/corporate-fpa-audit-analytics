-- ============================================================================
-- 03_pnl_and_variance_analysis.sql
-- Purpose: Monthly P&L (Actual vs Budget Variance) & Cash Conversion Cycle (CCC)
-- ============================================================================

-- 1. Monthly P&L Actual vs Budget by Cost Center & Account
CREATE OR REPLACE VIEW vw_pnl_actual_vs_budget AS
WITH balanced_entries AS (
    SELECT entry_id
    FROM gl_entries_clean
    GROUP BY entry_id
    HAVING ABS(SUM(debit_dzd) - SUM(credit_dzd)) <= 0.01
),
actuals AS (
    SELECT
        DATE_TRUNC('month', g.posting_date)::DATE AS period_date,
        g.cost_center_id,
        g.account_code,
        ROUND(
            SUM(
                CASE
                    WHEN coa.normal_balance = 'Credit' THEN g.credit_dzd - g.debit_dzd
                    ELSE g.debit_dzd - g.credit_dzd
                END
            ), 2
        ) AS actual_amount_dzd
    FROM gl_entries_clean g
    JOIN balanced_entries b    ON g.entry_id = b.entry_id
    JOIN chart_of_accounts coa ON g.account_code = coa.account_code
    WHERE coa.statement = 'P&L'
    GROUP BY 1, 2, 3
),
combined AS (
    SELECT
        COALESCE(b.period_date, a.period_date)       AS period_date,
        COALESCE(b.cost_center_id, a.cost_center_id) AS cost_center_id,
        COALESCE(b.account_code, a.account_code)     AS account_code,
        COALESCE(a.actual_amount_dzd, 0)             AS actual_amount_dzd,
        COALESCE(b.budget_amount_dzd, 0)             AS budget_amount_dzd
    FROM budget b
    FULL OUTER JOIN actuals a
        ON  b.period_date    = a.period_date
        AND b.cost_center_id = a.cost_center_id
        AND b.account_code   = a.account_code
)
SELECT
    c.period_date,
    c.cost_center_id,
    cc.cost_center_name,
    cc.division,
    c.account_code,
    coa.account_name,
    coa.account_type,
    c.actual_amount_dzd,
    c.budget_amount_dzd,
    ROUND(c.actual_amount_dzd - c.budget_amount_dzd, 2) AS variance_dzd,
    -- Favorable variance: Revenue above budget OR Expense below budget
    ROUND(
        CASE
            WHEN coa.account_type = 'Revenue' THEN c.actual_amount_dzd - c.budget_amount_dzd
            ELSE c.budget_amount_dzd - c.actual_amount_dzd
        END, 2
    ) AS favorable_variance_dzd,
    CASE
        WHEN c.budget_amount_dzd = 0 THEN NULL
        ELSE ROUND((c.actual_amount_dzd - c.budget_amount_dzd) / c.budget_amount_dzd * 100, 2)
    END AS variance_pct
FROM combined c
JOIN cost_centers cc       ON c.cost_center_id = cc.cost_center_id
JOIN chart_of_accounts coa ON c.account_code   = coa.account_code
ORDER BY c.period_date, c.cost_center_id, c.account_code;

-- 2. Executive Annual P&L Summary (Revenue, COGS, Gross Profit, OpEx, EBITDA)
CREATE OR REPLACE VIEW vw_pnl_executive_summary AS
SELECT
    ROUND(SUM(CASE WHEN account_type = 'Revenue' THEN actual_amount_dzd ELSE 0 END), 2) AS actual_revenue_dzd,
    ROUND(SUM(CASE WHEN account_type = 'Revenue' THEN budget_amount_dzd ELSE 0 END), 2) AS budget_revenue_dzd,
    ROUND(SUM(CASE WHEN account_type = 'COGS'    THEN actual_amount_dzd ELSE 0 END), 2) AS actual_cogs_dzd,
    ROUND(SUM(CASE WHEN account_type = 'COGS'    THEN budget_amount_dzd ELSE 0 END), 2) AS budget_cogs_dzd,
    ROUND(
        SUM(CASE WHEN account_type = 'Revenue' THEN actual_amount_dzd ELSE 0 END)
      - SUM(CASE WHEN account_type = 'COGS'    THEN actual_amount_dzd ELSE 0 END), 2
    ) AS actual_gross_profit_dzd,
    ROUND(SUM(CASE WHEN account_type = 'OpEx'    THEN actual_amount_dzd ELSE 0 END), 2) AS actual_opex_dzd,
    ROUND(SUM(CASE WHEN account_type = 'OpEx'    THEN budget_amount_dzd ELSE 0 END), 2) AS budget_opex_dzd,
    ROUND(
        SUM(CASE WHEN account_type = 'Revenue' THEN actual_amount_dzd ELSE 0 END)
      - SUM(CASE WHEN account_type = 'COGS'    THEN actual_amount_dzd ELSE 0 END)
      - SUM(CASE WHEN account_type = 'OpEx'    THEN actual_amount_dzd ELSE 0 END), 2
    ) AS actual_ebitda_dzd,
    ROUND(
        SUM(CASE WHEN account_type = 'Revenue' THEN budget_amount_dzd ELSE 0 END)
      - SUM(CASE WHEN account_type = 'COGS'    THEN budget_amount_dzd ELSE 0 END)
      - SUM(CASE WHEN account_type = 'OpEx'    THEN budget_amount_dzd ELSE 0 END), 2
    ) AS budget_ebitda_dzd
FROM vw_pnl_actual_vs_budget;

-- 3. Cash Conversion Cycle (average balances = (opening + closing) / 2)
--    DSO = avg AR / revenue * 365
--    DIO = avg inventory / direct materials COGS (5000) * 365
--    DPO = avg trade AP / inventory purchases * 365
CREATE OR REPLACE VIEW vw_cash_conversion_cycle AS
WITH balanced AS (
    SELECT entry_id FROM gl_entries_clean
    GROUP BY entry_id HAVING ABS(SUM(debit_dzd) - SUM(credit_dzd)) <= 0.01
),
g AS (SELECT c.* FROM gl_entries_clean c JOIN balanced USING (entry_id)),
x AS (
    SELECT
        SUM(CASE WHEN a.account_type = 'Revenue' THEN g.credit_dzd - g.debit_dzd ELSE 0 END) AS revenue,
        SUM(CASE WHEN g.account_code = '5000' THEN g.debit_dzd - g.credit_dzd ELSE 0 END)    AS materials_cogs,
        SUM(CASE WHEN g.account_code = '1300' AND g.entry_id <> 'JE-OPEN' THEN g.debit_dzd ELSE 0 END) AS purchases,
        SUM(CASE WHEN g.account_code = '1200' AND g.entry_id = 'JE-OPEN' THEN g.debit_dzd ELSE 0 END) AS open_ar,
        SUM(CASE WHEN g.account_code = '1200' THEN g.debit_dzd - g.credit_dzd ELSE 0 END)    AS close_ar,
        SUM(CASE WHEN g.account_code = '1300' AND g.entry_id = 'JE-OPEN' THEN g.debit_dzd ELSE 0 END) AS open_inv,
        SUM(CASE WHEN g.account_code = '1300' THEN g.debit_dzd - g.credit_dzd ELSE 0 END)    AS close_inv,
        SUM(CASE WHEN g.account_code = '2100' AND g.entry_id = 'JE-OPEN' THEN g.credit_dzd ELSE 0 END) AS open_ap,
        SUM(CASE WHEN g.account_code = '2100' THEN g.credit_dzd - g.debit_dzd ELSE 0 END)    AS close_ap
    FROM g JOIN chart_of_accounts a USING (account_code)
),
d AS (
    SELECT revenue, materials_cogs, purchases,
           (open_ar + close_ar) / 2   AS avg_ar,
           (open_inv + close_inv) / 2 AS avg_inv,
           (open_ap + close_ap) / 2   AS avg_ap
    FROM x
)
SELECT
    ROUND(revenue, 2)        AS annual_revenue_dzd,
    ROUND(materials_cogs, 2) AS annual_cogs_dzd,
    ROUND(avg_ar, 2)         AS accounts_receivable_dzd,
    ROUND(avg_inv, 2)        AS avg_inventory_dzd,
    ROUND(avg_ap, 2)         AS accounts_payable_dzd,
    ROUND(avg_ar / NULLIF(revenue, 0) * 365, 1)         AS dso_days,
    ROUND(avg_inv / NULLIF(materials_cogs, 0) * 365, 1) AS dio_days,
    ROUND(avg_ap / NULLIF(purchases, 0) * 365, 1)       AS dpo_days,
    ROUND(avg_ar / NULLIF(revenue, 0) * 365
        + avg_inv / NULLIF(materials_cogs, 0) * 365
        - avg_ap / NULLIF(purchases, 0) * 365, 1)       AS ccc_days
FROM d;

-- 4. Verification Output
SELECT * FROM vw_pnl_executive_summary;
SELECT * FROM vw_cash_conversion_cycle;
