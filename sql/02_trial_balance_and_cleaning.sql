-- ============================================================================
-- 02_trial_balance_and_cleaning.sql
-- Purpose: Data Quality Audit, Deduplication, JE Balance Check & Trial Balance
-- ============================================================================

-- 1. Create Data Quality Audit Log Table
DROP TABLE IF EXISTS dq_audit_log CASCADE;
CREATE TABLE dq_audit_log (
    audit_id        SERIAL PRIMARY KEY,
    check_name      VARCHAR(100) NOT NULL,
    issue_count     INT          NOT NULL,
    details         TEXT,
    checked_at      TIMESTAMP    DEFAULT CURRENT_TIMESTAMP
);

-- 2. Log Exact Duplicate Rows in gl_entries
WITH dup_check AS (
    SELECT
        entry_id,
        COUNT(*) AS dup_rows
    FROM (
        SELECT
            entry_id, posting_date, posting_timestamp, cost_center_id,
            account_code, debit_dzd, credit_dzd, created_by_user, description, approved_by_user,
            ROW_NUMBER() OVER (
                PARTITION BY entry_id, posting_date, posting_timestamp, cost_center_id,
                             account_code, debit_dzd, credit_dzd, created_by_user, description, approved_by_user
                ORDER BY entry_id
            ) AS rn
        FROM gl_entries
    ) sub
    WHERE rn > 1
    GROUP BY entry_id
)
INSERT INTO dq_audit_log (check_name, issue_count, details)
SELECT
    'Exact Duplicate GL Rows',
    COALESCE(SUM(dup_rows), 0),
    COALESCE(STRING_AGG(entry_id, ', '), 'None')
FROM dup_check;

-- 3. Create Deduplicated Clean GL Table (gl_entries_clean)
DROP TABLE IF EXISTS gl_entries_clean CASCADE;
CREATE TABLE gl_entries_clean AS
WITH ranked AS (
    SELECT
        entry_id,
        posting_date,
        posting_timestamp,
        cost_center_id,
        account_code,
        debit_dzd,
        credit_dzd,
        created_by_user,
        description,
        approved_by_user,
        ROW_NUMBER() OVER (
            PARTITION BY entry_id, posting_date, posting_timestamp, cost_center_id,
                         account_code, debit_dzd, credit_dzd, created_by_user, description, approved_by_user
            ORDER BY entry_id
        ) AS rn
    FROM gl_entries
)
SELECT
    entry_id,
    posting_date,
    posting_timestamp,
    cost_center_id,
    account_code,
    debit_dzd,
    credit_dzd,
    created_by_user,
    description,
    approved_by_user
FROM ranked
WHERE rn = 1;

-- 4. Check Unbalanced Journal Entries (Debit != Credit) & Log Them
WITH unbalanced_je AS (
    SELECT
        entry_id,
        SUM(debit_dzd)  AS total_debit,
        SUM(credit_dzd) AS total_credit,
        SUM(debit_dzd) - SUM(credit_dzd) AS imbalance_dzd
    FROM gl_entries_clean
    GROUP BY entry_id
    HAVING ABS(SUM(debit_dzd) - SUM(credit_dzd)) > 0.01
)
INSERT INTO dq_audit_log (check_name, issue_count, details)
SELECT
    'Unbalanced Journal Entries',
    COUNT(*),
    COALESCE(STRING_AGG(entry_id || ' (Diff: ' || ROUND(imbalance_dzd, 2) || ')', ', '), 'None')
FROM unbalanced_je;

-- 5. Create Trial Balance View (Excluding Unbalanced JEs for Clean Reporting)
CREATE OR REPLACE VIEW vw_trial_balance AS
WITH balanced_entries AS (
    SELECT entry_id
    FROM gl_entries_clean
    GROUP BY entry_id
    HAVING ABS(SUM(debit_dzd) - SUM(credit_dzd)) <= 0.01
)
SELECT
    coa.account_code,
    coa.account_name,
    coa.account_type,
    coa.statement,
    coa.normal_balance,
    ROUND(SUM(g.debit_dzd), 2)  AS total_debit_dzd,
    ROUND(SUM(g.credit_dzd), 2) AS total_credit_dzd,
    ROUND(
        CASE
            WHEN coa.normal_balance = 'Debit'  THEN SUM(g.debit_dzd - g.credit_dzd)
            WHEN coa.normal_balance = 'Credit' THEN SUM(g.credit_dzd - g.debit_dzd)
        END, 2
    ) AS ending_balance_dzd
FROM gl_entries_clean g
JOIN balanced_entries b  ON g.entry_id = b.entry_id
JOIN chart_of_accounts coa ON g.account_code = coa.account_code
GROUP BY
    coa.account_code, coa.account_name, coa.account_type,
    coa.statement, coa.normal_balance
ORDER BY coa.account_code;

-- 6. Verification Output
SELECT * FROM dq_audit_log;
SELECT * FROM vw_trial_balance;
SELECT
    ROUND(SUM(total_debit_dzd), 2)  AS tb_total_debit,
    ROUND(SUM(total_credit_dzd), 2) AS tb_total_credit,
    ROUND(SUM(total_debit_dzd) - SUM(total_credit_dzd), 2) AS tb_diff
FROM vw_trial_balance;