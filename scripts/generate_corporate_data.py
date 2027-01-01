"""Synthetic ERP data for FP&A and Journal Entry Testing. All data is simulated."""
from pathlib import Path
from datetime import datetime, timedelta
import numpy as np
import pandas as pd

rng = np.random.default_rng(42)
DATA_DIR = Path(__file__).resolve().parent.parent / "data"
DATA_DIR.mkdir(parents=True, exist_ok=True)
YEAR_END = datetime(2026, 12, 31, 23, 59)

COST_CENTERS = [
    ("CC-100", "Commercial & Sales", "Revenue", "A. Benali"),
    ("CC-200", "Operations & Supply Chain", "Operations", "S. Mansouri"),
    ("CC-300", "Finance & Accounting", "Corporate", "N. Haddad"),
    ("CC-400", "IT & Digital", "Corporate", "K. Meziane"),
    ("CC-500", "Human Resources", "Corporate", "L. Khelifi"),
]
ACCOUNTS = [
    ("4000", "Revenue - Core Products", "Revenue", "Credit", "P&L"),
    ("4100", "Revenue - Services", "Revenue", "Credit", "P&L"),
    ("5000", "COGS - Direct Materials", "COGS", "Debit", "P&L"),
    ("5100", "COGS - Manufacturing Overhead", "COGS", "Debit", "P&L"),
    ("6100", "OpEx - Salaries & Benefits", "OpEx", "Debit", "P&L"),
    ("6200", "OpEx - Rent & Utilities", "OpEx", "Debit", "P&L"),
    ("6300", "OpEx - Marketing & Travel", "OpEx", "Debit", "P&L"),
    ("6400", "OpEx - Software & Cloud", "OpEx", "Debit", "P&L"),
    ("1000", "Cash & Bank", "Asset", "Debit", "Balance Sheet"),
    ("1200", "Accounts Receivable (AR)", "Asset", "Debit", "Balance Sheet"),
    ("1300", "Inventory", "Asset", "Debit", "Balance Sheet"),
    ("1400", "Prepayments & Deposits", "Asset", "Debit", "Balance Sheet"),
    ("2100", "Accounts Payable (AP)", "Liability", "Credit", "Balance Sheet"),
    ("3000", "Opening Equity", "Equity", "Credit", "Balance Sheet"),
]
# (cost center, account): monthly budget in DZD. Only Sales earns revenue.
BUDGET = {
    ("CC-100", "4000"): 17_000_000, ("CC-100", "4100"): 4_200_000,
    ("CC-100", "5000"): 8_100_000,  ("CC-200", "5100"): 2_100_000,
    ("CC-100", "6100"): 1_400_000,  ("CC-100", "6300"): 900_000,
    ("CC-200", "6100"): 1_100_000,  ("CC-200", "6200"): 650_000,
    ("CC-300", "6100"): 600_000,    ("CC-300", "6400"): 120_000,
    ("CC-400", "6100"): 550_000,    ("CC-400", "6400"): 480_000,
    ("CC-500", "6100"): 420_000,    ("CC-500", "6300"): 100_000,
}
# Actual / budget ratio: defines the story the dashboard should reveal.
PERFORMANCE = {"4000": 0.93, "4100": 0.97, "5000": 0.95, "5100": 1.06,
               "6100": 1.01, "6200": 0.98, "6300": 1.14, "6400": 0.92}
PREPARERS = ["u_finance_1", "u_finance_2", "u_sales_ops", "u_ap_clerk"]
APPROVERS = ["u_controller", "u_cfo"]

entries, answer_key = [], []
counter = 0


def workday(d):
    """Algerian weekend is Friday (4) and Saturday (5): move to Sunday."""
    while d.weekday() in (4, 5):
        d += timedelta(days=1)
    return d


def at_office_hours(d):
    return d.replace(hour=int(rng.integers(8, 18)), minute=int(rng.integers(0, 60)))


def season(month):
    return 1.0 + 0.08 * np.sin((month - 1) * np.pi / 6.0)


def add_je(dt, cc, lines, desc, user=None, approver=None, entry_id=None):
    """lines = [(account, debit, credit)]. One header per entry."""
    global counter
    if entry_id is None:
        counter += 1
        entry_id = f"JE-{counter:06d}"
    user = user or str(rng.choice(PREPARERS))
    approver = approver or str(rng.choice(APPROVERS))
    for acc, dr, cr in lines:
        entries.append((entry_id, dt.strftime("%Y-%m-%d"), dt.strftime("%Y-%m-%d %H:%M:%S"),
                        cc, acc, round(dr, 2), round(cr, 2), user, desc, approver))
    return entry_id


def simple(dt, cc, dr, cr, amount, desc, **kw):
    amount = round(float(amount), 2)
    return add_je(dt, cc, [(dr, amount, 0), (cr, 0, amount)], desc, **kw)


def settle(start, lo, hi, cc, dr, cr, amount, desc):
    due = workday(start + timedelta(days=int(rng.integers(lo, hi))))
    if due <= YEAR_END:  # otherwise it stays open at year end
        simple(at_office_hours(due), cc, dr, cr, amount, desc)


# Opening balances (1 January 2026 is a Thursday)
opening = datetime(2026, 1, 1, 9, 0)
ob = {"1000": 31_482_915.40, "1200": 30_217_684.25, "1300": 13_864_327.80, "2100": 9_418_562.35}
add_je(opening, "CC-300",
       [("1000", ob["1000"], 0), ("1200", ob["1200"], 0), ("1300", ob["1300"], 0),
        ("2100", 0, ob["2100"]),
        ("3000", 0, ob["1000"] + ob["1200"] + ob["1300"] - ob["2100"])],
       "Opening balances", user="u_finance_1", approver="u_cfo", entry_id="JE-OPEN")
for share in (0.5, 0.5):
    settle(opening, 10, 55, "CC-100", "1000", "1200", ob["1200"] * share, "Customer collection")
    settle(opening, 5, 40, "CC-200", "2100", "1000", ob["2100"] * share, "Vendor payment")


def split(total, n):
    w = rng.uniform(0.7, 1.3, n)
    return total * w / w.sum()


for month in range(1, 13):
    days = [d for d in (datetime(2026, month, i) for i in range(1, 29)) if d.weekday() not in (4, 5)]

    def pick():
        return at_office_hours(days[int(rng.integers(0, len(days)))])

    for (cc, acc), monthly in BUDGET.items():
        actual = monthly * season(month) * PERFORMANCE[acc] * rng.uniform(0.95, 1.05)
        if acc in ("4000", "4100"):
            for amt in split(actual, 14 if acc == "4000" else 6):
                dt = pick()
                simple(dt, cc, "1200", acc, amt, "Sales invoice")
                settle(dt, 35, 75, cc, "1000", "1200", amt, "Customer collection")
        elif acc == "5000":
            for amt in split(actual, 10):
                simple(pick(), cc, "5000", "1300", amt, "COGS recognition")
            for amt in split(actual * rng.uniform(0.97, 1.05), 6):  # purchases on credit
                dt = pick()
                simple(dt, "CC-200", "1300", "2100", amt, "Inventory purchase")
                settle(dt, 30, 60, "CC-200", "2100", "1000", amt, "Vendor payment")
        else:  # overhead and OpEx are paid in cash
            for amt in split(actual, 3):
                simple(pick(), cc, acc, "1000", amt, "Expense payment")


# ---------------- Injected anomalies (whole entries) ----------------
OPEX_LINES = [k for k in BUDGET if k[1].startswith("6")]


def opex_line():
    return OPEX_LINES[int(rng.integers(0, len(OPEX_LINES)))]


def inject(kind, dt, amount, user=None, approver=None, cc=None, acc=None):
    if acc is None:
        cc, acc = opex_line()
    eid = simple(dt, cc, acc, "1000", amount, "Manual journal", user=user, approver=approver)
    answer_key.append((eid, kind))
    return eid


def random_day():
    d = datetime(2026, int(rng.integers(1, 13)), int(rng.integers(1, 27)))
    return at_office_hours(workday(d))


for _ in range(8):  # Friday or Saturday
    d = random_day()
    d += timedelta(days=(int(rng.choice([4, 5])) - d.weekday()) % 7)
    inject("Weekend Posting", d, rng.uniform(20_000, 90_000))
for _ in range(6):
    inject("Out-of-Hours Posting", random_day().replace(hour=int(rng.choice([1, 2, 22, 23]))),
           rng.uniform(20_000, 90_000))
for _ in range(4):
    inject("Unauthorized User", random_day(), rng.uniform(20_000, 90_000), user="u_admin_ext")
for _ in range(5):
    u = str(rng.choice(PREPARERS))
    inject("Self-Approval (SoD)", random_day(), rng.uniform(20_000, 90_000), user=u, approver=u)
for amt in (1_500_000, 2_000_000, 1_200_000):
    inject("High-Value Rounded Amount", random_day(), amt, cc="CC-300", acc="1400")
for _ in range(2):  # debit and credit differ
    d = random_day()
    dr = round(float(rng.uniform(50_000, 120_000)), 2)
    cc, acc = opex_line()
    eid = add_je(d, cc, [(acc, dr, 0), ("1000", 0, round(dr * 0.8, 2))], "Manual journal")
    answer_key.append((eid, "Unbalanced Journal Entry"))

# Legitimate entries that look suspicious (expected false positives)
for m in (3, 9):
    simple(at_office_hours(workday(datetime(2026, m, 5))), "CC-200", "1400", "1000",
           1_000_000, "Contractual rent instalment")

COLUMNS = ["entry_id", "posting_date", "posting_timestamp", "cost_center_id", "account_code",
           "debit_dzd", "credit_dzd", "created_by_user", "description", "approved_by_user"]
gl = pd.DataFrame(entries, columns=COLUMNS)

# Duplicates: the same entry loaded twice by the ERP interface
originals = gl[gl.description == "Expense payment"].entry_id.unique()
for eid in rng.choice(originals, 4, replace=False):
    gl = pd.concat([gl, gl[gl.entry_id == eid]], ignore_index=True)
    answer_key.append((str(eid), "Duplicate Entry"))

budget = pd.DataFrame(
    [(2026, f"2026-{m:02d}-01", cc, acc, round(v * season(m), 2))
     for m in range(1, 13) for (cc, acc), v in BUDGET.items()],
    columns=["fiscal_year", "period_date", "cost_center_id", "account_code", "budget_amount_dzd"])

pd.DataFrame(COST_CENTERS, columns=["cost_center_id", "cost_center_name", "division", "owner_name"]
             ).to_csv(DATA_DIR / "cost_centers.csv", index=False)
pd.DataFrame(ACCOUNTS, columns=["account_code", "account_name", "account_type", "normal_balance", "statement"]
             ).to_csv(DATA_DIR / "chart_of_accounts.csv", index=False)
budget.to_csv(DATA_DIR / "budget.csv", index=False)
gl.to_csv(DATA_DIR / "gl_entries.csv", index=False)
pd.DataFrame(answer_key, columns=["entry_id", "anomaly_type"]).to_csv(DATA_DIR / "anomaly_answer_key.csv", index=False)
print(f"budget: {len(budget)} rows | gl_entries: {len(gl)} rows | injected anomalies: {len(answer_key)}")
