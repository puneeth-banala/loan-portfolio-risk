-- ============================================================
-- LOAN RISK PROJECT - STEP 4: MART LAYER (TABLES FOR POWER BI)
-- Turns loan-level tables into small grouped tables.
-- No loan IDs go into the MART schema.
--
-- Vintage = the year the loan started.
-- Serious = first time 90+ days late, lender owned, or a distressed exit.
-- ============================================================

USE WAREHOUSE LOAN_WH;
USE SCHEMA LOAN_RISK_DB.MART;


-- ============================================================
-- PART A: ONE OUTCOME ROW PER LOAN (stays in CLEAN)
-- ============================================================

CREATE OR REPLACE TABLE LOAN_RISK_DB.CLEAN.LOAN_OUTCOMES AS
WITH EVENTS AS (
  SELECT
    LOAN_ID,
    MIN(IFF(IS_SERIOUS = 1, LOAN_AGE, NULL))       AS AGE_WHEN_SERIOUS,
    MIN(IFF(STAGE = 'Paid off', LOAN_AGE, NULL))   AS AGE_WHEN_PAID_OFF,
    MAX(IS_SERIOUS)                                AS EVER_SERIOUS
  FROM LOAN_RISK_DB.CLEAN.LOAN_MONTHS
  GROUP BY LOAN_ID
)
SELECT
  L.LOAN_ID, L.VINTAGE_YEAR, L.PROPERTY_STATE,
  L.CREDIT_BAND, L.LTV_BAND, L.DTI_BAND,
  E.AGE_WHEN_SERIOUS,
  E.AGE_WHEN_PAID_OFF,
  E.EVER_SERIOUS,
  IFF(COALESCE(E.AGE_WHEN_SERIOUS, 9999) <= 24, 1, 0) AS SERIOUS_BY_24,
  IFF(COALESCE(E.AGE_WHEN_SERIOUS, 9999) <= 36, 1, 0) AS SERIOUS_BY_36
FROM LOAN_RISK_DB.CLEAN.LOANS L
JOIN EVENTS E ON E.LOAN_ID = L.LOAN_ID;


-- ============================================================
-- PART B: DIMENSION TABLES (the "filter by" tables)
-- SORT_ORDER keeps bands in a sensible order in Power BI.
-- ============================================================

CREATE OR REPLACE TABLE DIM_MONTH AS
SELECT DISTINCT
  REPORT_MONTH,
  YEAR(REPORT_MONTH)    AS REPORT_YEAR,
  QUARTER(REPORT_MONTH) AS REPORT_QUARTER,
  MONTH(REPORT_MONTH)   AS REPORT_MONTH_NO
FROM LOAN_RISK_DB.CLEAN.LOAN_MONTHS;

-- FAIR_AGE is the age that at least 99% of that vintage's loans have had
-- time to reach. Vintage lines should stop there. We use 99% and not 100%
-- because a few loans have an unusually late first payment date.
CREATE OR REPLACE TABLE DIM_VINTAGE AS
WITH TIME_AVAILABLE AS (
  SELECT L.VINTAGE_YEAR,
         DATEDIFF('month', L.FIRST_PAYMENT_MONTH, X.LAST_MONTH) AS MONTHS_AVAILABLE
  FROM LOAN_RISK_DB.CLEAN.LOANS L
  CROSS JOIN (SELECT MAX(REPORT_MONTH) AS LAST_MONTH
              FROM LOAN_RISK_DB.CLEAN.LOAN_MONTHS) X
)
SELECT VINTAGE_YEAR,
       PERCENTILE_DISC(0.01) WITHIN GROUP (ORDER BY MONTHS_AVAILABLE) AS FAIR_AGE,
       MIN(MONTHS_AVAILABLE) AS SHORTEST_AGE,
       COUNT_IF(MONTHS_AVAILABLE < 36) AS LOANS_UNDER_36_MONTHS
FROM TIME_AVAILABLE
GROUP BY VINTAGE_YEAR;

CREATE OR REPLACE TABLE DIM_CREDIT_BAND (CREDIT_BAND VARCHAR, SORT_ORDER INTEGER);
INSERT INTO DIM_CREDIT_BAND VALUES
  ('Below 660', 1), ('660-699', 2), ('700-739', 3),
  ('740-779', 4), ('780 and above', 5), ('Unknown', 6);

CREATE OR REPLACE TABLE DIM_LTV_BAND (LTV_BAND VARCHAR, SORT_ORDER INTEGER);
INSERT INTO DIM_LTV_BAND VALUES
  ('60% or less', 1), ('61-80%', 2), ('81-90%', 3), ('Above 90%', 4), ('Unknown', 5);

CREATE OR REPLACE TABLE DIM_DTI_BAND (DTI_BAND VARCHAR, SORT_ORDER INTEGER);
INSERT INTO DIM_DTI_BAND VALUES
  ('20% or less', 1), ('21-30%', 2), ('31-40%', 3), ('Above 40%', 4), ('Unknown', 5);

CREATE OR REPLACE TABLE DIM_STAGE (STAGE VARCHAR, SORT_ORDER INTEGER);
INSERT INTO DIM_STAGE VALUES
  ('On time', 1), ('30-59 days late', 2), ('60-89 days late', 3),
  ('90+ days late', 4), ('Lender owned', 5), ('Paid off', 6),
  ('Distressed exit', 7), ('Other exit', 8);

CREATE OR REPLACE TABLE DIM_STATE (STATE_CODE VARCHAR, STATE_NAME VARCHAR);
INSERT INTO DIM_STATE VALUES
  ('AL','Alabama'), ('AK','Alaska'), ('AZ','Arizona'), ('AR','Arkansas'),
  ('CA','California'), ('CO','Colorado'), ('CT','Connecticut'), ('DE','Delaware'),
  ('DC','District of Columbia'), ('FL','Florida'), ('GA','Georgia'), ('HI','Hawaii'),
  ('ID','Idaho'), ('IL','Illinois'), ('IN','Indiana'), ('IA','Iowa'),
  ('KS','Kansas'), ('KY','Kentucky'), ('LA','Louisiana'), ('ME','Maine'),
  ('MD','Maryland'), ('MA','Massachusetts'), ('MI','Michigan'), ('MN','Minnesota'),
  ('MS','Mississippi'), ('MO','Missouri'), ('MT','Montana'), ('NE','Nebraska'),
  ('NV','Nevada'), ('NH','New Hampshire'), ('NJ','New Jersey'), ('NM','New Mexico'),
  ('NY','New York'), ('NC','North Carolina'), ('ND','North Dakota'), ('OH','Ohio'),
  ('OK','Oklahoma'), ('OR','Oregon'), ('PA','Pennsylvania'), ('RI','Rhode Island'),
  ('SC','South Carolina'), ('SD','South Dakota'), ('TN','Tennessee'), ('TX','Texas'),
  ('UT','Utah'), ('VT','Vermont'), ('VA','Virginia'), ('WA','Washington'),
  ('WV','West Virginia'), ('WI','Wisconsin'), ('WY','Wyoming'),
  ('PR','Puerto Rico'), ('GU','Guam'), ('VI','US Virgin Islands');


-- ============================================================
-- PART C: FACT TABLES (the numbers)
-- ============================================================

-- Page 1. One row = month + vintage + credit band.
CREATE OR REPLACE TABLE FACT_MONTHLY AS
SELECT
  M.REPORT_MONTH, L.VINTAGE_YEAR, L.CREDIT_BAND,
  SUM(M.IS_ACTIVE)                                             AS ACTIVE_LOANS,
  SUM(IFF(M.IS_ACTIVE = 1, M.CURRENT_BALANCE, 0))              AS ACTIVE_BALANCE,
  COUNT_IF(M.STAGE = '30-59 days late')                        AS LATE_30_59,
  COUNT_IF(M.STAGE = '60-89 days late')                        AS LATE_60_89,
  COUNT_IF(M.STAGE IN ('90+ days late', 'Lender owned'))       AS LATE_90_PLUS,
  COUNT_IF(M.STAGE = 'Paid off')                               AS PAID_OFF_LOANS,
  COUNT_IF(M.STAGE = 'Distressed exit')                        AS DISTRESSED_EXITS,
  COUNT_IF(M.STAGE = 'Other exit')                             AS OTHER_EXITS
FROM LOAN_RISK_DB.CLEAN.LOAN_MONTHS M
JOIN LOAN_RISK_DB.CLEAN.LOANS L ON L.LOAN_ID = M.LOAN_ID
GROUP BY M.REPORT_MONTH, L.VINTAGE_YEAR, L.CREDIT_BAND;

-- Page 2. One row = vintage + credit band + loan age.
-- Counts each loan once, at the age it first became serious or was paid off.
CREATE OR REPLACE TABLE FACT_VINTAGE_AGE AS
SELECT VINTAGE_YEAR, CREDIT_BAND, LOAN_AGE,
       SUM(NEW_SERIOUS)  AS NEW_SERIOUS_LOANS,
       SUM(NEW_PAID_OFF) AS NEW_PAID_OFF_LOANS
FROM (
  SELECT VINTAGE_YEAR, CREDIT_BAND, AGE_WHEN_SERIOUS AS LOAN_AGE,
         1 AS NEW_SERIOUS, 0 AS NEW_PAID_OFF
  FROM LOAN_RISK_DB.CLEAN.LOAN_OUTCOMES
  WHERE AGE_WHEN_SERIOUS IS NOT NULL
  UNION ALL
  SELECT VINTAGE_YEAR, CREDIT_BAND, AGE_WHEN_PAID_OFF, 0, 1
  FROM LOAN_RISK_DB.CLEAN.LOAN_OUTCOMES
  WHERE AGE_WHEN_PAID_OFF IS NOT NULL
) EVENTS
GROUP BY VINTAGE_YEAR, CREDIT_BAND, LOAN_AGE;

-- Page 3. One row = month + vintage + credit band + from stage + to stage.
-- LAG() fetches the same loan's stage in the previous row. A move is
-- counted only when that row is exactly one month earlier.
CREATE OR REPLACE TABLE FACT_TRANSITIONS AS
WITH STEPS AS (
  SELECT
    LOAN_ID, REPORT_MONTH, STAGE AS TO_STAGE,
    LAG(STAGE) OVER (PARTITION BY LOAN_ID ORDER BY REPORT_MONTH)        AS FROM_STAGE,
    LAG(REPORT_MONTH) OVER (PARTITION BY LOAN_ID ORDER BY REPORT_MONTH) AS FROM_MONTH
  FROM LOAN_RISK_DB.CLEAN.LOAN_MONTHS
)
SELECT
  S.REPORT_MONTH, L.VINTAGE_YEAR, L.CREDIT_BAND,
  S.FROM_STAGE, S.TO_STAGE,
  COUNT(*) AS LOANS_MOVED
FROM STEPS S
JOIN LOAN_RISK_DB.CLEAN.LOANS L ON L.LOAN_ID = S.LOAN_ID
WHERE S.FROM_MONTH = DATEADD('month', -1, S.REPORT_MONTH)
  AND S.FROM_STAGE NOT IN ('Paid off', 'Distressed exit', 'Other exit')
GROUP BY S.REPORT_MONTH, L.VINTAGE_YEAR, L.CREDIT_BAND, S.FROM_STAGE, S.TO_STAGE;

-- Page 4. One row = vintage + credit band + LTV band + DTI band.
CREATE OR REPLACE TABLE FACT_SEGMENTS AS
SELECT VINTAGE_YEAR, CREDIT_BAND, LTV_BAND, DTI_BAND,
       COUNT(*)           AS LOANS,
       SUM(SERIOUS_BY_24) AS SERIOUS_BY_24,
       SUM(SERIOUS_BY_36) AS SERIOUS_BY_36
FROM LOAN_RISK_DB.CLEAN.LOAN_OUTCOMES
GROUP BY VINTAGE_YEAR, CREDIT_BAND, LTV_BAND, DTI_BAND;

-- Pages 1 and 4. One row = state + vintage + credit band.
CREATE OR REPLACE TABLE FACT_STATE AS
SELECT PROPERTY_STATE AS STATE_CODE, VINTAGE_YEAR, CREDIT_BAND,
       COUNT(*)           AS LOANS,
       SUM(SERIOUS_BY_24) AS SERIOUS_BY_24,
       SUM(SERIOUS_BY_36) AS SERIOUS_BY_36
FROM LOAN_RISK_DB.CLEAN.LOAN_OUTCOMES
GROUP BY PROPERTY_STATE, VINTAGE_YEAR, CREDIT_BAND;


-- ============================================================
-- PART D: CHECKS (run one at a time with Ctrl + Enter)
-- ============================================================

-- CHECK 1: all 7 lines should say PASS.
WITH RESULTS AS (
  SELECT 1 AS CHECK_NO, 'Segment loans match clean loans' AS CHECK_NAME,
         (SELECT SUM(LOANS) FROM FACT_SEGMENTS) AS MART_RESULT,
         (SELECT COUNT(*) FROM LOAN_RISK_DB.CLEAN.LOANS) AS EXPECTED
  UNION ALL
  SELECT 2, 'State loans match clean loans',
         (SELECT SUM(LOANS) FROM FACT_STATE),
         (SELECT COUNT(*) FROM LOAN_RISK_DB.CLEAN.LOANS)
  UNION ALL
  SELECT 3, 'Monthly rows are all counted once',
         (SELECT SUM(ACTIVE_LOANS + PAID_OFF_LOANS + DISTRESSED_EXITS + OTHER_EXITS) FROM FACT_MONTHLY),
         (SELECT COUNT(*) FROM LOAN_RISK_DB.CLEAN.LOAN_MONTHS)
  UNION ALL
  SELECT 4, 'Active balance matches clean',
         (SELECT SUM(ACTIVE_BALANCE) FROM FACT_MONTHLY),
         (SELECT SUM(CURRENT_BALANCE) FROM LOAN_RISK_DB.CLEAN.LOAN_MONTHS WHERE IS_ACTIVE = 1)
  UNION ALL
  SELECT 5, 'Serious loans match clean',
         (SELECT SUM(NEW_SERIOUS_LOANS) FROM FACT_VINTAGE_AGE),
         (SELECT COUNT(DISTINCT LOAN_ID) FROM LOAN_RISK_DB.CLEAN.LOAN_MONTHS WHERE IS_SERIOUS = 1)
  UNION ALL
  SELECT 6, 'Paid off loans match clean',
         (SELECT SUM(NEW_PAID_OFF_LOANS) FROM FACT_VINTAGE_AGE),
         (SELECT COUNT(DISTINCT LOAN_ID) FROM LOAN_RISK_DB.CLEAN.LOAN_MONTHS WHERE STAGE = 'Paid off')
  UNION ALL
  SELECT 7, 'States missing from DIM_STATE',
         (SELECT COUNT(*) FROM FACT_STATE F LEFT JOIN DIM_STATE D ON D.STATE_CODE = F.STATE_CODE
          WHERE D.STATE_CODE IS NULL),
         0
)
SELECT CHECK_NO, CHECK_NAME, MART_RESULT, EXPECTED,
       IFF(MART_RESULT = EXPECTED, 'PASS', 'FAIL') AS STATUS
FROM RESULTS
ORDER BY CHECK_NO;

-- CHECK 2: roll rates. Of all loans in each stage,
-- what percent moved where by the next month?
SELECT T.FROM_STAGE, T.TO_STAGE,
       SUM(T.LOANS_MOVED) AS LOANS_MOVED,
       ROUND(100 * SUM(T.LOANS_MOVED)
             / SUM(SUM(T.LOANS_MOVED)) OVER (PARTITION BY T.FROM_STAGE), 2) AS PERCENT_OF_FROM_STAGE
FROM FACT_TRANSITIONS T
JOIN DIM_STAGE F ON F.STAGE = T.FROM_STAGE
JOIN DIM_STAGE G ON G.STAGE = T.TO_STAGE
GROUP BY T.FROM_STAGE, T.TO_STAGE, F.SORT_ORDER, G.SORT_ORDER
ORDER BY F.SORT_ORDER, G.SORT_ORDER;

-- CHECK 3: DTI bands, serious within 36 months.
SELECT S.DTI_BAND,
       SUM(S.LOANS) AS LOANS,
       SUM(S.SERIOUS_BY_36) AS SERIOUS_LOANS,
       ROUND(100 * SUM(S.SERIOUS_BY_36) / SUM(S.LOANS), 2) AS SERIOUS_PERCENT
FROM FACT_SEGMENTS S
JOIN DIM_DTI_BAND D ON D.DTI_BAND = S.DTI_BAND
GROUP BY S.DTI_BAND, D.SORT_ORDER
ORDER BY D.SORT_ORDER;

-- CHECK 4: ten highest states, only where there are 2,000+ loans.
SELECT D.STATE_NAME,
       SUM(F.LOANS) AS LOANS,
       SUM(F.SERIOUS_BY_36) AS SERIOUS_LOANS,
       ROUND(100 * SUM(F.SERIOUS_BY_36) / SUM(F.LOANS), 2) AS SERIOUS_PERCENT
FROM FACT_STATE F
JOIN DIM_STATE D ON D.STATE_CODE = F.STATE_CODE
GROUP BY D.STATE_NAME
HAVING SUM(F.LOANS) >= 2000
ORDER BY SERIOUS_PERCENT DESC
LIMIT 10;

-- CHECK 5: size of each table, and the fair age for each vintage.
SELECT 'FACT_MONTHLY' AS TABLE_NAME, COUNT(*) AS TABLE_ROWS FROM FACT_MONTHLY
UNION ALL SELECT 'FACT_VINTAGE_AGE', COUNT(*) FROM FACT_VINTAGE_AGE
UNION ALL SELECT 'FACT_TRANSITIONS', COUNT(*) FROM FACT_TRANSITIONS
UNION ALL SELECT 'FACT_SEGMENTS', COUNT(*) FROM FACT_SEGMENTS
UNION ALL SELECT 'FACT_STATE', COUNT(*) FROM FACT_STATE
UNION ALL SELECT 'Fair age for ' || VINTAGE_YEAR, FAIR_AGE FROM DIM_VINTAGE;
