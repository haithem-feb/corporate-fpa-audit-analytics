DROP TABLE IF EXISTS gl_entries CASCADE;
DROP TABLE IF EXISTS budget CASCADE;
DROP TABLE IF EXISTS chart_of_accounts CASCADE;
DROP TABLE IF EXISTS cost_centers CASCADE;

CREATE TABLE cost_centers (
    cost_center_id   VARCHAR(20) PRIMARY KEY,
    cost_center_name VARCHAR(100) NOT NULL,
    division         VARCHAR(50)  NOT NULL,
    owner_name       VARCHAR(100) NOT NULL
);

CREATE TABLE chart_of_accounts (
    account_code   VARCHAR(20) PRIMARY KEY,
    account_name   VARCHAR(120) NOT NULL,
    account_type   VARCHAR(30)  NOT NULL,
    normal_balance VARCHAR(10)  NOT NULL,
    statement      VARCHAR(30)  NOT NULL
);

CREATE TABLE budget (
    fiscal_year       INT           NOT NULL,
    period_date       DATE          NOT NULL,
    cost_center_id    VARCHAR(20)   NOT NULL REFERENCES cost_centers(cost_center_id),
    account_code      VARCHAR(20)   NOT NULL REFERENCES chart_of_accounts(account_code),
    budget_amount_dzd NUMERIC(18,2) NOT NULL
);

CREATE TABLE gl_entries (
    entry_id          VARCHAR(30)   NOT NULL,
    posting_date      DATE          NOT NULL,
    posting_timestamp TIMESTAMP     NOT NULL,
    cost_center_id    VARCHAR(20)   NOT NULL REFERENCES cost_centers(cost_center_id),
    account_code      VARCHAR(20)   NOT NULL REFERENCES chart_of_accounts(account_code),
    debit_dzd         NUMERIC(18,2) NOT NULL DEFAULT 0,
    credit_dzd        NUMERIC(18,2) NOT NULL DEFAULT 0,
    created_by_user   VARCHAR(50)   NOT NULL,
    description       TEXT,
    approved_by_user  VARCHAR(50)   NOT NULL
);

-- Load order: cost_centers, chart_of_accounts, budget, gl_entries.
-- In psql (from the project folder):
--   \copy cost_centers      FROM 'data/cost_centers.csv'      CSV HEADER
--   \copy chart_of_accounts FROM 'data/chart_of_accounts.csv' CSV HEADER
--   \copy budget            FROM 'data/budget.csv'            CSV HEADER
--   \copy gl_entries        FROM 'data/gl_entries.csv'        CSV HEADER
-- In pgAdmin: right-click table > Import/Export Data > Import, Header ON.