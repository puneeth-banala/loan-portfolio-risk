# Loan Portfolio Risk Dashboard

A four-page Power BI report that looks at 200,000 real US home loans and asks a simple question: **which loans are going bad, when does it happen, and what should the lender do about it?**

![Overview page](images/1_overview.png)

**Tools:** Snowflake (SQL), Power BI (DAX), Python for file checks

[See the full report as a PDF](Loan%20Portfolio%20Risk.pdf)

## What I found

1. **Late payments are slowly rising again.** In June 2026, 2.56% of active loans were 30+ days late, up 0.29 points in a year.
2. **2022 loans did about twice as badly as 2021 loans.** 2.95% became 90+ days late within 36 months, against 1.40%.
3. **The second missed payment is the turning point.** 41.5% of loans that are 30-59 days late are back on time the next month. At 60-89 days late, only 16.5% are.
4. **Credit score alone is not enough.** Loans with a 660-699 score and debt-to-income of 20% or less went seriously late less often (3.83%) than loans with a 700-739 score and debt-to-income above 40% (6.17%).

## What I would suggest

- Contact borrowers after the first missed payment, not the second.
- Look at credit score and debt-to-income together. Check loans by hand when the score is below 700 and debt-to-income is above 40%.
- Be careful with a strict minimum score. A 700 cut-off would have avoided 39% of the seriously late loans, but it would also have turned away 17% of all borrowers. That is about 11 good loans lost for every late one avoided.

## The four pages

| Page | Question it answers |
|---|---|
| Overview | Is the portfolio getting healthier? |
| Loan Years | Which year's loans turned out weaker, compared at the same age? |
| Roll Rates | Where do borrowers slip, and who recovers? |
| Action | What would a minimum credit score have done to past loans? |

![Loan Years page](images/2_loan_years.png)

![Roll Rates page](images/3_roll_rates.png)

![Action page](images/4_action.png)

## How it works

```
Freddie Mac text files  ->  Snowflake RAW  ->  CLEAN  ->  MART  ->  Power BI
```

- **RAW:** files loaded as text, exactly as downloaded, so codes like `01` keep their zero.
- **CLEAN:** proper dates and numbers, missing codes (999, 9999) turned into blanks, and one plain-English stage for each loan and month.
- **MART:** small grouped tables for Power BI. The 8.9 million monthly rows become tables of about 21,000 rows or fewer.

The Power BI model is a star schema with 5 fact tables and shared dimension tables.

![Data model](images/5_model.png)

Some parts I had to think about:

- **Counting active loans.** The same loan appears every month, so months are never added together. The cards use the latest month only.
- **Comparing loan years fairly.** A 2018 loan has had more time to go bad than a 2022 loan. Each year is compared at the same loan age, and each line stops at the age that 99% of that year's loans have had time to reach.
- **Roll rates.** `LAG()` finds each loan's stage in the month before. A move is counted only when the two months are really next to each other.
- **Checks.** Row counts and totals are compared between layers, and 11 Power BI results are tested against the Snowflake results.

## Files

| Folder | What is inside |
|---|---|
| `sql/` | Load, clean and mart scripts, in the order they run |
| `dax/` | All measures, with the tests |
| `python/` | Scripts that check the raw files before loading |
| `theme/` | Power BI colour theme |
| `images/` | Screenshots of the report and the model |

## Limits

- This is a sample of 50,000 loans from each of 2018, 2019, 2021 and 2022. It is not Freddie Mac's whole portfolio.
- COVID payment pauses affected the 2018 and 2019 loans, so being 90+ days late then did not always mean the borrower was in serious trouble.
- "Seriously late" means 90+ days late, taken over by the lender, or ended in a distressed sale. It does not mean the lender lost money. Too few loans ended in a loss to compare groups.
- The cut-off test looks back at past loans. It does not predict future ones.
- These are US home loans. The method can be used for Indian loans, but the numbers cannot.

## Data

Freddie Mac [Single-Family Loan-Level Dataset](https://www.freddiemac.com/research/datasets/sf-loanlevel-dataset), 2018, 2019, 2021 and 2022 sample files, with payments up to June 2026. Freddie Mac says the data is unaudited and may change.

The raw data is not in this repository, because its terms do not allow sharing it. The `.pbix` file is left out for the same reason. To run this project, register on Freddie Mac's site and download the sample files yourself.

This is an independent student project for learning and research. It is not connected to or approved by Freddie Mac.

## About me

Banala Puneeth, final-year Computer Science student. [LinkedIn](https://www.linkedin.com/in/puneeth-banala)
