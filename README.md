# Corporate FP&A & Automated Audit Analytics

Python, PostgreSQL and Power BI (IBCS-inspired).

> **Synthetic data:** every figure, user and journal entry is simulated. Anomalies were injected on purpose to test the audit queries.

## Scope
1. **FP&A:** Actual vs Budget, EBITDA bridge by cost center, Cash Conversion Cycle.
2. **Journal Entry Testing:** 7 SQL rules over the full general ledger.

## FY 2026 results
| KPI | Actual | Budget | Variance |
|---|---:|---:|---:|
| Revenue (M DZD) | 239.09 | 254.40 | -15.31 (-6.0%) |
| EBITDA (M DZD) | 41.89 | 56.16 | -14.27 |
| EBITDA margin | 17.5% | 22.1% | -4.6 pts |

EBITDA variance by cost center (M DZD): Commercial & Sales -12.33, Operations -1.72, HR -0.38, Finance -0.03, IT +0.20. Only Commercial & Sales earns revenue; other cost centers carry costs only.

**Working capital:** DSO 46.5, DIO 56.4, DPO 35.1, **CCC 67.8 days**. Cutting DSO by 10 days would release about 6.55M DZD.

CCC method (average of opening and closing balances): DSO = AR / revenue; DIO = inventory / direct materials COGS; DPO = trade AP / inventory purchases; all x 365.

## Audit results
| Rule | Risk | Alerts |
|---|---|---:|
| Self-approval (SoD) | Critical | 5 |
| Unauthorized user | Critical | 4 |
| Unbalanced entry | Critical | 2 |
| Out-of-hours (before 07:00 or from 19:00) | High | 6 |
| Round amount of at least 1M DZD | High | 5 |
| Duplicate entry | High | 4 |
| Weekend (Friday-Saturday) | Medium | 8 |

**Validation:** the rules detected 32 of 32 injected anomalies and raised 2 false positives (contractual rent instalments), a precision of 94%. Full detection is expected because the anomalies were designed around these rules; it shows the queries work as specified, not how they would perform on real data.

Unbalanced entries are excluded from the trial balance and P&L.

## Dashboards
### 1. Executive FP&A Summary & Cash Conversion Cycle
![Executive FP&A & CCC](docs/01_executive_fpa_ccc.png)

### 2. EBITDA Bridge & Variance Analysis
![EBITDA Bridge](docs/02_ebitda_bridge.png)

### 3. Automated Audit & Anomaly Detection
![Audit Alerts](docs/03_audit_alerts.png)

## Reproduce
1. `python scripts/generate_corporate_data.py`
2. Create the database `fpa_audit_analytics`, run `sql/01`, load the four CSV files, then run `sql/02` to `sql/05`.
3. Refresh the Power BI report.
