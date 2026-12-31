-- ============================================================
-- LOAN RISK PROJECT - STEP 2: CLEAN LAYER
-- Reads the RAW tables and builds two clean tables:
--   CLEAN.LOANS        one row = one loan
--   CLEAN.LOAN_MONTHS  one row = one loan in one month
-- The RAW tables are never changed.
-- ============================================================

USE WAREHOUSE LOAN_WH;
USE SCHEMA LOAN_RISK_DB.CLEAN;


-- ============================================================
-- PART A: CLEAN.LOANS
-- 1. TYPED turns text into numbers and dates, and turns the
--    missing codes (999, 9999) into NULL.
-- 2. The final SELECT adds the bands we will compare.
-- ============================================================

CREATE OR REPLACE TABLE LOANS AS
WITH TYPED AS (
  SELECT
    LOAN_ID,
    -- Loan ID F19Q10000056 means year 2019, quarter 1
    2000 + TRY_TO_NUMBER(SUBSTR(LOAN_ID, 2, 2))
      - IFF(SUBSTR(LOAN_ID, 2, 2) = '99', 100, 0)       AS VINTAGE_YEAR,
    TRY_TO_NUMBER(SUBSTR(LOAN_ID, 5, 1))                AS VINTAGE_QUARTER,
    TRY_TO_DATE(FIRST_PAYMENT_DATE || '01', 'YYYYMMDD') AS FIRST_PAYMENT_MONTH,
    TRY_TO_DATE(MATURITY_DATE || '01', 'YYYYMMDD')      AS MATURITY_MONTH,
    NULLIF(TRY_TO_NUMBER(CREDIT_SCORE), 9999)           AS CREDIT_SCORE,
    NULLIF(TRY_TO_NUMBER(ORIGINAL_LTV), 999)            AS LTV,
    NULLIF(TRY_TO_NUMBER(ORIGINAL_DTI), 999)            AS DTI,
    TRY_TO_NUMBER(ORIGINAL_UPB, 14, 2)                  AS ORIGINAL_BALANCE,
    TRY_TO_NUMBER(ORIGINAL_INTEREST_RATE, 6, 3)         AS INTEREST_RATE,
    TRY_TO_NUMBER(ORIGINAL_LOAN_TERM)                   AS LOAN_TERM_MONTHS,
    PROPERTY_STATE,
    PROPERTY_TYPE,
    LOAN_PURPOSE,
    OCCUPANCY_STATUS,
    CHANNEL,
    NULLIF(FIRST_TIME_HOMEBUYER, '9')                   AS FIRST_TIME_HOMEBUYER
  FROM LOAN_RISK_DB.RAW.ORIGINATION
)
SELECT
  TYPED.*,
  VINTAGE_YEAR || ' Q' || VINTAGE_QUARTER AS VINTAGE,
  CASE
    WHEN CREDIT_SCORE IS NULL THEN 'Unknown'
    WHEN CREDIT_SCORE < 660 THEN 'Below 660'
    WHEN CREDIT_SCORE < 700 THEN '660-699'
    WHEN CREDIT_SCORE < 740 THEN '700-739'
    WHEN CREDIT_SCORE < 780 THEN '740-779'
    ELSE '780 and above'
  END AS CREDIT_BAND,
  CASE
    WHEN LTV IS NULL THEN 'Unknown'
    WHEN LTV <= 60 THEN '60% or less'
    WHEN LTV <= 80 THEN '61-80%'
    WHEN LTV <= 90 THEN '81-90%'
    ELSE 'Above 90%'
  END AS LTV_BAND,
  CASE
    WHEN DTI IS NULL THEN 'Unknown'
    WHEN DTI <= 20 THEN '20% or less'
    WHEN DTI <= 30 THEN '21-30%'
    WHEN DTI <= 40 THEN '31-40%'
    ELSE 'Above 40%'
  END AS DTI_BAND
FROM TYPED;


-- ============================================================
-- PART B: CLEAN.LOAN_MONTHS
-- MONTHS_LATE is a number (0, 1, 2, 3...). Letter codes become NULL.
-- STAGE is the plain-English status for that month.
-- ============================================================

CREATE OR REPLACE TABLE LOAN_MONTHS AS
WITH TYPED AS (
  SELECT
    LOAN_ID,
    TRY_TO_DATE(REPORTING_PERIOD || '01', 'YYYYMMDD') AS REPORT_MONTH,
    TRY_TO_NUMBER(LOAN_AGE)                           AS LOAN_AGE,
    TRY_TO_NUMBER(CURRENT_UPB, 14, 2)                 AS CURRENT_BALANCE,
    TRY_TO_NUMBER(ZERO_BALANCE_REMOVAL_UPB, 14, 2)    AS BALANCE_AT_EXIT,
    DELINQUENCY_STATUS                                AS STATUS_CODE,
    TRY_TO_NUMBER(DELINQUENCY_STATUS)                 AS MONTHS_LATE,
    ZERO_BALANCE_CODE                                 AS EXIT_CODE,
    TRY_TO_NUMBER(CURRENT_INTEREST_RATE, 6, 3)        AS INTEREST_RATE,
    BORROWER_ASSISTANCE_PLAN,
    TRY_TO_NUMBER(ACTUAL_LOSS, 14, 2)                 AS ACTUAL_LOSS
  FROM LOAN_RISK_DB.RAW.PERFORMANCE
)
SELECT
  TYPED.*,
  CASE
    -- How the loan ended comes first
    WHEN EXIT_CODE = '01' THEN 'Paid off'
    WHEN EXIT_CODE IN ('02', '03', '09') THEN 'Distressed exit'
    WHEN EXIT_CODE IS NOT NULL THEN 'Other exit'
    -- Otherwise, how late the payment is
    WHEN STATUS_CODE = 'RA' THEN 'Lender owned'
    WHEN MONTHS_LATE = 0 THEN 'On time'
    WHEN MONTHS_LATE = 1 THEN '30-59 days late'
    WHEN MONTHS_LATE = 2 THEN '60-89 days late'
    WHEN MONTHS_LATE >= 3 THEN '90+ days late'
    ELSE 'Unknown'
  END AS STAGE,
  -- 1 while the loan is still running that month, otherwise 0
  IFF(EXIT_CODE IS NULL, 1, 0) AS IS_ACTIVE,
  -- 1 if the loan is seriously late or ended badly that month
  IFF(COALESCE(MONTHS_LATE, 0) >= 3
      OR COALESCE(STATUS_CODE, '') = 'RA'
      OR COALESCE(EXIT_CODE, '') IN ('02', '03', '09'), 1, 0) AS IS_SERIOUS
FROM TYPED;


-- ============================================================
-- PART C: CHECKS (run one at a time with Ctrl + Enter)
-- ============================================================

-- CHECK 1: all 7 lines should say PASS.
WITH RESULTS AS (
  SELECT 1 AS CHECK_NO, 'Loans match raw' AS CHECK_NAME,
         (SELECT COUNT(*) FROM LOANS) AS CLEAN_RESULT,
         (SELECT COUNT(*) FROM LOAN_RISK_DB.RAW.ORIGINATION) AS EXPECTED
  UNION ALL
  SELECT 2 AS CHECK_NO, 'Loan-months match raw' AS CHECK_NAME,
         (SELECT COUNT(*) FROM LOAN_MONTHS) AS CLEAN_RESULT,
         (SELECT COUNT(*) FROM LOAN_RISK_DB.RAW.PERFORMANCE) AS EXPECTED
  UNION ALL
  SELECT 3 AS CHECK_NO, 'Original loan amounts have the same total' AS CHECK_NAME,
         (SELECT SUM(ORIGINAL_BALANCE) FROM LOANS) AS CLEAN_RESULT,
         (SELECT SUM(TO_NUMBER(ORIGINAL_UPB, 14, 2)) FROM LOAN_RISK_DB.RAW.ORIGINATION) AS EXPECTED
  UNION ALL
  SELECT 4 AS CHECK_NO, 'Monthly balances have the same total' AS CHECK_NAME,
         (SELECT SUM(CURRENT_BALANCE) FROM LOAN_MONTHS) AS CLEAN_RESULT,
         (SELECT SUM(TO_NUMBER(CURRENT_UPB, 14, 2)) FROM LOAN_RISK_DB.RAW.PERFORMANCE) AS EXPECTED
  UNION ALL
  SELECT 5 AS CHECK_NO, 'Months that failed to become dates' AS CHECK_NAME,
         (SELECT COUNT(*) FROM LOAN_MONTHS WHERE REPORT_MONTH IS NULL) AS CLEAN_RESULT,
         0 AS EXPECTED
  UNION ALL
  SELECT 6 AS CHECK_NO, 'Rows with an unknown stage' AS CHECK_NAME,
         (SELECT COUNT(*) FROM LOAN_MONTHS WHERE STAGE = 'Unknown') AS CLEAN_RESULT,
         0 AS EXPECTED
  UNION ALL
  SELECT 7 AS CHECK_NO, 'Loans with a bad vintage' AS CHECK_NAME,
         (SELECT COUNT(*) FROM LOANS WHERE VINTAGE IS NULL OR VINTAGE_QUARTER NOT BETWEEN 1 AND 4) AS CLEAN_RESULT,
         0 AS EXPECTED
)
SELECT CHECK_NO, CHECK_NAME, CLEAN_RESULT, EXPECTED,
       IFF(CLEAN_RESULT = EXPECTED, 'PASS', 'FAIL') AS STATUS
FROM RESULTS
ORDER BY CHECK_NO;

-- CHECK 2: rows in each stage.
SELECT STAGE,
       COUNT(*) AS LOAN_MONTHS,
       COUNT(DISTINCT LOAN_ID) AS LOANS
FROM LOAN_MONTHS
GROUP BY STAGE
ORDER BY LOAN_MONTHS DESC;

-- CHECK 3: the first real finding. Share of loans in each credit band
-- that were ever 90+ days late or ended badly.
WITH EVER_SERIOUS AS (
  SELECT LOAN_ID, MAX(IS_SERIOUS) AS WAS_SERIOUS
  FROM LOAN_MONTHS
  GROUP BY LOAN_ID
)
SELECT L.CREDIT_BAND,
       COUNT(*) AS LOANS,
       SUM(E.WAS_SERIOUS) AS SERIOUS_LOANS,
       ROUND(100 * SUM(E.WAS_SERIOUS) / COUNT(*), 2) AS SERIOUS_PERCENT
FROM LOANS L
JOIN EVER_SERIOUS E ON E.LOAN_ID = L.LOAN_ID
GROUP BY L.CREDIT_BAND
ORDER BY SERIOUS_PERCENT DESC;

-- CHECK 4: how much information is missing.
SELECT COUNT_IF(CREDIT_SCORE IS NULL) AS MISSING_CREDIT_SCORE,
       COUNT_IF(LTV IS NULL)          AS MISSING_LTV,
       COUNT_IF(DTI IS NULL)          AS MISSING_DTI
FROM LOANS;
