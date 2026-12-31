-- ============================================================
-- LOAN RISK PROJECT - STEP 3: ADD 2018, 2021 AND 2022
--
-- Before running: upload the 6 .gz files from the
-- upload_to_snowflake folder to the LOAN_FILES stage.
-- ============================================================

USE WAREHOUSE LOAN_WH;
USE SCHEMA LOAN_RISK_DB.RAW;

-- You should see 8 files: the two 2019 files and the six new ones.
LIST @LOAN_FILES;

-- Snowflake remembers which files it has already loaded,
-- so the 2019 files are skipped and not loaded twice.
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


-- CHECK 1: rows loaded from each file.
-- Compare with the row counts printed by prepare_years.py.
SELECT SOURCE_FILE, COUNT(*) AS ROWS_LOADED
FROM ORIGINATION
GROUP BY SOURCE_FILE
UNION ALL
SELECT SOURCE_FILE, COUNT(*)
FROM PERFORMANCE
GROUP BY SOURCE_FILE
ORDER BY SOURCE_FILE;

-- CHECK 2: all three results should be 0.
SELECT
  (SELECT COUNT(*) - COUNT(DISTINCT LOAN_ID)
   FROM ORIGINATION) AS REPEATED_LOANS,
  (SELECT COUNT(*) - COUNT(DISTINCT LOAN_ID, REPORTING_PERIOD)
   FROM PERFORMANCE) AS REPEATED_LOAN_MONTHS,
  (SELECT COUNT(*)
   FROM PERFORMANCE P
   LEFT JOIN ORIGINATION O ON O.LOAN_ID = P.LOAN_ID
   WHERE O.LOAN_ID IS NULL) AS PAYMENTS_WITHOUT_A_LOAN;


-- ============================================================
-- NOW GO BACK TO 02_clean_layer.sql AND RUN PART A AND PART B
-- AGAIN. That rebuilds the clean tables with all four years.
-- Then come back here for CHECK 3.
-- ============================================================

-- CHECK 3: each year compared at the same age.
-- Share of loans that became 90+ days late (or ended badly)
-- within their first 24 and 36 months.
WITH FIRST_SERIOUS AS (
  SELECT LOAN_ID, MIN(LOAN_AGE) AS AGE_WHEN_SERIOUS
  FROM LOAN_RISK_DB.CLEAN.LOAN_MONTHS
  WHERE IS_SERIOUS = 1
  GROUP BY LOAN_ID
)
SELECT L.VINTAGE_YEAR,
       COUNT(*) AS LOANS,
       ROUND(100 * COUNT_IF(F.AGE_WHEN_SERIOUS <= 24) / COUNT(*), 2) AS SERIOUS_BY_24_MONTHS,
       ROUND(100 * COUNT_IF(F.AGE_WHEN_SERIOUS <= 36) / COUNT(*), 2) AS SERIOUS_BY_36_MONTHS
FROM LOAN_RISK_DB.CLEAN.LOANS L
LEFT JOIN FIRST_SERIOUS F ON F.LOAN_ID = L.LOAN_ID
GROUP BY L.VINTAGE_YEAR
ORDER BY L.VINTAGE_YEAR;
