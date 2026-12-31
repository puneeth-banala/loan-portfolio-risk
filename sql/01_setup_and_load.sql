-- ============================================================
-- LOAN RISK PROJECT - STEP 1: SET UP AND LOAD RAW DATA
-- Source: Freddie Mac Single-Family Loan-Level Dataset, 2019 sample
-- Column order: Freddie Mac General User Guide, July 2026
--
-- Run PART A, then upload the two .txt files, then run PART B and C.
-- ============================================================


-- ============================================================
-- PART A: SET UP (run this first)
-- ============================================================

-- XSMALL is the cheapest size. It switches itself off after 60 idle seconds.
CREATE WAREHOUSE IF NOT EXISTS LOAN_WH
  WAREHOUSE_SIZE = 'XSMALL'
  AUTO_SUSPEND = 60
  AUTO_RESUME = TRUE
  INITIALLY_SUSPENDED = TRUE;

CREATE DATABASE IF NOT EXISTS LOAN_RISK_DB;
CREATE SCHEMA IF NOT EXISTS LOAN_RISK_DB.RAW;    -- data exactly as downloaded
CREATE SCHEMA IF NOT EXISTS LOAN_RISK_DB.CLEAN;  -- correct types, codes handled
CREATE SCHEMA IF NOT EXISTS LOAN_RISK_DB.MART;   -- small tables for Power BI

USE WAREHOUSE LOAN_WH;
USE SCHEMA LOAN_RISK_DB.RAW;

-- The files are pipe separated and have no header row.
CREATE FILE FORMAT IF NOT EXISTS PIPE_FORMAT
  TYPE = 'CSV'
  FIELD_DELIMITER = '|'
  SKIP_HEADER = 0
  TRIM_SPACE = TRUE
  EMPTY_FIELD_AS_NULL = TRUE
  NULL_IF = ('');

-- A stage is a holding area for files before they go into tables.
CREATE STAGE IF NOT EXISTS LOAN_FILES
  FILE_FORMAT = PIPE_FORMAT;

-- Every raw column is VARCHAR on purpose, so codes like '00' and '01'
-- keep their leading zero. Types are fixed later, in the CLEAN layer.

-- One row = one loan
CREATE TABLE IF NOT EXISTS ORIGINATION (
  CREDIT_SCORE              VARCHAR,  -- 1  (9999 = missing)
  FIRST_PAYMENT_DATE        VARCHAR,  -- 2  YYYYMM
  FIRST_TIME_HOMEBUYER      VARCHAR,  -- 3
  MATURITY_DATE             VARCHAR,  -- 4  YYYYMM
  MSA_CODE                  VARCHAR,  -- 5
  MI_PERCENT                VARCHAR,  -- 6  mortgage insurance %
  NUMBER_OF_UNITS           VARCHAR,  -- 7
  OCCUPANCY_STATUS          VARCHAR,  -- 8
  ORIGINAL_CLTV             VARCHAR,  -- 9  (999 = missing)
  ORIGINAL_DTI              VARCHAR,  -- 10 debt-to-income (999 = missing)
  ORIGINAL_UPB              VARCHAR,  -- 11 original loan amount
  ORIGINAL_LTV              VARCHAR,  -- 12 loan-to-value (999 = missing)
  ORIGINAL_INTEREST_RATE    VARCHAR,  -- 13
  CHANNEL                   VARCHAR,  -- 14
  PREPAYMENT_PENALTY        VARCHAR,  -- 15
  AMORTIZATION_TYPE         VARCHAR,  -- 16
  PROPERTY_STATE            VARCHAR,  -- 17
  PROPERTY_TYPE             VARCHAR,  -- 18
  POSTAL_CODE_3             VARCHAR,  -- 19 first three digits only
  LOAN_ID                   VARCHAR,  -- 20
  LOAN_PURPOSE              VARCHAR,  -- 21
  ORIGINAL_LOAN_TERM        VARCHAR,  -- 22 in months
  NUMBER_OF_BORROWERS       VARCHAR,  -- 23
  SELLER_NAME               VARCHAR,  -- 24
  SUPER_CONFORMING_FLAG     VARCHAR,  -- 25
  PRE_HARP_LOAN_ID          VARCHAR,  -- 26
  SPECIAL_ELIGIBILITY       VARCHAR,  -- 27
  HARP_INDICATOR            VARCHAR,  -- 28
  VALUATION_METHOD          VARCHAR,  -- 29
  INTEREST_ONLY_FLAG        VARCHAR,  -- 30
  VANTAGE_SCORE             VARCHAR,  -- 31 (9999 = missing)
  SOURCE_FILE               VARCHAR   -- added by us: which file the row came from
);

-- One row = one loan in one month
CREATE TABLE IF NOT EXISTS PERFORMANCE (
  LOAN_ID                   VARCHAR,  -- 1
  REPORTING_PERIOD          VARCHAR,  -- 2  YYYYMM
  CURRENT_UPB               VARCHAR,  -- 3  balance still owed
  DELINQUENCY_STATUS        VARCHAR,  -- 4  00 = on time, 01 = 30-59 days late...
  LOAN_AGE                  VARCHAR,  -- 5  in months
  REMAINING_MONTHS          VARCHAR,  -- 6
  DEFECT_SETTLEMENT_DATE    VARCHAR,  -- 7
  MODIFICATION_FLAG         VARCHAR,  -- 8
  ZERO_BALANCE_CODE         VARCHAR,  -- 9  why the loan ended (01 = paid off)
  ZERO_BALANCE_DATE         VARCHAR,  -- 10 YYYYMM
  CURRENT_INTEREST_RATE     VARCHAR,  -- 11
  NON_INTEREST_BEARING_UPB  VARCHAR,  -- 12
  LAST_PAID_INSTALLMENT     VARCHAR,  -- 13 YYYYMM
  MI_RECOVERIES             VARCHAR,  -- 14
  NET_SALES_PROCEEDS        VARCHAR,  -- 15
  NON_MI_RECOVERIES         VARCHAR,  -- 16
  TOTAL_EXPENSES            VARCHAR,  -- 17
  LEGAL_COSTS               VARCHAR,  -- 18
  MAINTENANCE_COSTS         VARCHAR,  -- 19
  TAXES_AND_INSURANCE       VARCHAR,  -- 20
  MISC_EXPENSES             VARCHAR,  -- 21
  ACTUAL_LOSS               VARCHAR,  -- 22
  CUMULATIVE_MOD_COST       VARCHAR,  -- 23
  RATE_STEP_INDICATOR       VARCHAR,  -- 24
  PAYMENT_DEFERRAL_FLAG     VARCHAR,  -- 25
  ESTIMATED_LTV             VARCHAR,  -- 26 (999 = missing)
  ZERO_BALANCE_REMOVAL_UPB  VARCHAR,  -- 27
  DELINQUENT_INTEREST       VARCHAR,  -- 28
  DISASTER_DELINQUENCY      VARCHAR,  -- 29
  BORROWER_ASSISTANCE_PLAN  VARCHAR,  -- 30
  CURRENT_MOD_COST          VARCHAR,  -- 31
  INTEREST_BEARING_UPB      VARCHAR,  -- 32
  MI_CANCELLATION_FLAG      VARCHAR,  -- 33
  SERVICER_NAME             VARCHAR,  -- 34
  BANKRUPTCY_CRAMDOWN_COST  VARCHAR,  -- 35
  SOURCE_FILE               VARCHAR   -- added by us
);


-- ============================================================
-- STOP HERE. Upload sample_orig_2019.txt and sample_perf_2019.txt
-- to the LOAN_FILES stage in LOAN_RISK_DB > RAW. Then carry on.
-- ============================================================


-- ============================================================
-- PART B: LOAD
-- ============================================================

USE WAREHOUSE LOAN_WH;
USE SCHEMA LOAN_RISK_DB.RAW;

-- You should see both files listed here.
LIST @LOAN_FILES;

COPY INTO ORIGINATION
FROM (
  SELECT $1, $2, $3, $4, $5, $6, $7, $8, $9, $10,
         $11, $12, $13, $14, $15, $16, $17, $18, $19, $20,
         $21, $22, $23, $24, $25, $26, $27, $28, $29, $30,
         $31, METADATA$FILENAME
  FROM @LOAN_FILES
)
PATTERN = '.*sample_orig_[0-9]{4}[.]txt.*'
FILE_FORMAT = (FORMAT_NAME = 'PIPE_FORMAT')
ON_ERROR = 'ABORT_STATEMENT';

COPY INTO PERFORMANCE
FROM (
  SELECT $1, $2, $3, $4, $5, $6, $7, $8, $9, $10,
         $11, $12, $13, $14, $15, $16, $17, $18, $19, $20,
         $21, $22, $23, $24, $25, $26, $27, $28, $29, $30,
         $31, $32, $33, $34, $35, METADATA$FILENAME
  FROM @LOAN_FILES
)
PATTERN = '.*sample_perf_[0-9]{4}[.]txt.*'
FILE_FORMAT = (FORMAT_NAME = 'PIPE_FORMAT')
ON_ERROR = 'ABORT_STATEMENT';


-- ============================================================
-- PART C: CHECKS
-- ============================================================

-- CHECK 1: every line should say PASS.
-- The two expected row counts come from check_files.py (2019 files only).
SELECT 'Origination rows = 50,000' AS CHECK_NAME,
       COUNT(*) AS RESULT,
       IFF(COUNT(*) = 50000, 'PASS', 'FAIL') AS STATUS
FROM ORIGINATION
UNION ALL
SELECT 'Performance rows = 1,977,122',
       COUNT(*),
       IFF(COUNT(*) = 1977122, 'PASS', 'FAIL')
FROM PERFORMANCE
UNION ALL
SELECT 'Repeated loan IDs in origination = 0',
       COUNT(*) - COUNT(DISTINCT LOAN_ID),
       IFF(COUNT(*) = COUNT(DISTINCT LOAN_ID), 'PASS', 'FAIL')
FROM ORIGINATION
UNION ALL
SELECT 'Repeated loan-months in performance = 0',
       COUNT(*) - COUNT(DISTINCT LOAN_ID, REPORTING_PERIOD),
       IFF(COUNT(*) = COUNT(DISTINCT LOAN_ID, REPORTING_PERIOD), 'PASS', 'FAIL')
FROM PERFORMANCE
UNION ALL
SELECT 'Performance rows with no matching loan = 0',
       COUNT(*),
       IFF(COUNT(*) = 0, 'PASS', 'FAIL')
FROM PERFORMANCE P
LEFT JOIN ORIGINATION O ON O.LOAN_ID = P.LOAN_ID
WHERE O.LOAN_ID IS NULL;

-- CHECK 2: first and last month in the data.
SELECT MIN(REPORTING_PERIOD) AS FIRST_MONTH,
       MAX(REPORTING_PERIOD) AS LAST_MONTH,
       COUNT(DISTINCT LOAN_ID) AS LOANS_WITH_HISTORY
FROM PERFORMANCE;

-- CHECK 3: how many loan-months are in each late stage.
SELECT DELINQUENCY_STATUS,
       COUNT(*) AS LOAN_MONTHS,
       ROUND(100 * RATIO_TO_REPORT(COUNT(*)) OVER (), 2) AS PERCENT_OF_ROWS
FROM PERFORMANCE
GROUP BY DELINQUENCY_STATUS
ORDER BY DELINQUENCY_STATUS;

-- CHECK 4: why loans ended (blank = still running that month).
SELECT ZERO_BALANCE_CODE,
       COUNT(*) AS LOAN_MONTHS,
       COUNT(DISTINCT LOAN_ID) AS LOANS
FROM PERFORMANCE
GROUP BY ZERO_BALANCE_CODE
ORDER BY ZERO_BALANCE_CODE;
