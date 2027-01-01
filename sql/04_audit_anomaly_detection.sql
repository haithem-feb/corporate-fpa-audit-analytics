-- ============================================================================
-- 04_audit_anomaly_detection.sql
-- Automated Journal Entry Testing: one alert per (entry, rule).
-- Amount = entry total on the debit side (counted once).
-- ============================================================================
CREATE OR REPLACE VIEW vw_audit_anomalies AS
WITH je AS (
    SELECT
        entry_id,
        MIN(posting_date)      AS posting_date,
        MIN(posting_timestamp) AS posting_timestamp,
        MIN(cost_center_id)    AS cost_center_id,
        MIN(account_code) FILTER (WHERE debit_dzd > 0) AS account_code,
        SUM(debit_dzd)         AS amount_dzd,
        SUM(debit_dzd) - SUM(credit_dzd) AS imbalance,
        MIN(created_by_user)   AS created_by_user,
        MIN(approved_by_user)  AS approved_by_user
    FROM gl_entries_clean
    GROUP BY entry_id
),
dups AS (
    SELECT DISTINCT entry_id
    FROM gl_entries
    GROUP BY entry_id, posting_date, posting_timestamp, cost_center_id, account_code,
             debit_dzd, credit_dzd, created_by_user, description, approved_by_user
    HAVING COUNT(*) > 1
),
alerts AS (
    -- Algerian weekend: Friday (DOW 5) and Saturday (DOW 6)
    SELECT entry_id, 'Weekend Posting' AS anomaly_type, 'Medium' AS risk_level,
           'Posted on ' || TO_CHAR(posting_timestamp, 'FMDay') AS audit_note, amount_dzd
    FROM je WHERE EXTRACT(DOW FROM posting_timestamp) IN (5, 6)
    UNION ALL
    SELECT entry_id, 'Out-of-Hours Posting', 'High',
           'Posted at ' || TO_CHAR(posting_timestamp, 'HH24:MI'), amount_dzd
    FROM je WHERE EXTRACT(HOUR FROM posting_timestamp) < 7
               OR EXTRACT(HOUR FROM posting_timestamp) >= 19
    UNION ALL
    SELECT entry_id, 'Unauthorized User', 'Critical',
           'Entry created by restricted account: ' || created_by_user, amount_dzd
    FROM je WHERE created_by_user = 'u_admin_ext'
    UNION ALL
    SELECT entry_id, 'Self-Approval (SoD)', 'Critical',
           'Created and approved by ' || created_by_user, amount_dzd
    FROM je WHERE created_by_user = approved_by_user
    UNION ALL
    SELECT entry_id, 'High-Value Rounded Amount', 'High',
           'Exact multiple of 100,000 DZD, at least 1M', amount_dzd
    FROM je WHERE amount_dzd >= 1000000 AND MOD(amount_dzd, 100000) = 0
    UNION ALL
    SELECT entry_id, 'Unbalanced Journal Entry', 'Critical',
           'Debit/Credit imbalance of ' || ROUND(ABS(imbalance), 2) || ' DZD', amount_dzd
    FROM je WHERE ABS(imbalance) > 0.01
    UNION ALL
    SELECT je.entry_id, 'Duplicate Entry', 'High',
           'Entry loaded more than once in raw GL', je.amount_dzd
    FROM je JOIN dups USING (entry_id)
)
SELECT je.entry_id, je.posting_date, je.posting_timestamp, je.cost_center_id, je.account_code,
       al.amount_dzd, je.created_by_user, al.anomaly_type, al.risk_level, al.audit_note
FROM alerts al
JOIN je USING (entry_id);

CREATE OR REPLACE VIEW vw_audit_summary AS
SELECT anomaly_type, risk_level, COUNT(*) AS alert_count,
       ROUND(SUM(amount_dzd), 2) AS total_flagged_amount_dzd
FROM vw_audit_anomalies
GROUP BY anomaly_type, risk_level
ORDER BY CASE risk_level WHEN 'Critical' THEN 1 WHEN 'High' THEN 2 ELSE 3 END, alert_count DESC;

SELECT * FROM vw_audit_summary;



