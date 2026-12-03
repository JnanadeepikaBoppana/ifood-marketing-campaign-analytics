# Where Should the Next Campaign Dollar Go?
### Multi-channel campaign performance & customer segmentation · PostgreSQL + Power BI

A food and beverage retailer has sent six marketing campaigns to its whole customer list, and every one of them lost money. Using 2,240 customer records, this project works out who actually responds, which channels serve the best customers, and how far down the list the next campaign should go before it stops paying for itself.

**Stack:** PostgreSQL (cleaning, RFM scoring, profit modeling, validation) → Power BI (4-page dashboard)
**Data:** iFood marketing analyst case dataset (public): demographics, spend by category, purchases by channel, and responses to six campaigns.

---

## Key findings

**1. Blanket campaigns lose money; targeting turns a profit.**
The latest campaign went to all 2,212 customers, got a 15.1% response and lost **2,973**. At $3 per contact and $11 per response, a campaign breaks even at a **27.3%** response rate. Ranking customers by what was known *before* the campaign (past acceptances, recency, spend) and contacting only the top **12.5%** produces the best result: **+844**, a swing of about 3,800 from the blanket send.

**2. The result holds on customers the model never saw.**
On a 70/30 train/test split, the held-out customers show the same pattern: profitable at shallow depths, losing money at full coverage. The test set breaks even slightly earlier (~40% vs ~48% of the list), so the safe reading is to be a little *more* selective.

**3. It survives pessimistic assumptions.**
Raising contact cost 30% *and* cutting margin 20% at the same time still leaves targeting profitable (+354). The assumptions change how deep to go (46% of the list → 18%), never whether to target. No scenario favors blanket sending.

| Scenario | Break-even response | Profitable down to | Peak profit |
|---|---|---|---|
| Baseline (cost 3, revenue 11) | 27.3% | top 46% | +844 |
| Cost +30% | 35.5% | top 28% | +647 |
| Margin −20% | 34.1% | top 32% | +543 |
| Both | 44.3% | top 18% | +354 |

**4. Revenue is highly concentrated.**
Five RFM segments: the top three (Champions, Loyal, At Risk) are **59% of customers and 95% of revenue**. Champions alone are 14% of customers and ~30% of revenue, spending ~$1,250 each against ~$74 for low-value customers.

**5. "At Risk" is the biggest retention opportunity.**
High spenders who haven't bought recently make up 24% of customers and hold 39% of revenue. Winning them back is worth more than acquiring new low-value buyers.

**6. Channel mix, measured correctly.**
The dataset's "deals" column counts discounted purchases, which also appear under web, catalog or store. Counting it as a fourth channel double-counts. Across the three real channels: **Store 46%, Web 33%, Catalog 21%**, and 18.5% of purchases used a discount. Catalog skews heavily to high-value customers (Champions average 5.3 catalog orders vs 0.4–0.5 for low-value segments), so it works as a premium channel, not a mass one.

## Dashboard (Power BI)
`dashboard/marketing_analytics_dashboard.pbix` has four pages:
1. **Executive Overview:** KPI cards, revenue by segment, channel mix
2. **Campaign ROI:** profit by campaign, coverage vs profit frontier
3. **Segmentation:** RFM segment sizes, revenue share and channel behavior
4. **Validation & Sensitivity:** train vs test profit curves, stress-test scenarios

Open it in Power BI Desktop (free). If prompted, point the data source to `data/marketing_mart.csv`.

## Approach
| Step | Script | What it does |
|---|---|---|
| 0 | `sql/00_create_raw_table.sql` | Creates the raw table (load the CSV right after) |
| 1 | `sql/01_build_marts.sql` | Cleans the data (drops 24 missing incomes, 1 income outlier, 3 impossible ages; regroups junk marital-status values), builds the customer table, scores RFM with `NTILE`, builds campaign and segment views |
| 2 | `sql/02_coverage_profit_frontier.sql` | Ranks customers using pre-campaign data only and computes profit at every contact depth |
| 3 | `sql/03_train_test_validation.sql` | Deterministic 70/30 split (hash of customer ID) to test the ranking out of sample |
| 4 | `sql/04_sensitivity_analysis.sql` | Re-runs the economics under four cost/margin scenarios |
| 5 | `sql/05_channel_mix_corrected.sql` | Channel mix without double-counting discounted purchases |

## How to run
```bash
createdb ifood
psql -d ifood -f sql/00_create_raw_table.sql
psql -d ifood -c "\copy raw_customers FROM 'data/marketing_campaign.csv' WITH (FORMAT csv, HEADER true, NULL '')"
for f in sql/0[1-5]_*.sql; do psql -d ifood -f "$f"; done
```
In pgAdmin: run `00`, import `data/marketing_campaign.csv` into `raw_customers` (Header = Yes, NULL string blank), then run `01`–`05` in order. Tested on PostgreSQL 16.

## Limitations
- **Economics come from the dataset.** The $3 cost and $11 revenue per response are the case study's figures, not real campaign costs. The sensitivity analysis exists because of this.
- **Small test set.** The held-out set has 659 customers and 86 responders, so trust the *shape* of the curve more than exact dollar figures.
- **One campaign to evaluate.** Only the latest campaign can be scored this way (earlier ones are used as inputs to the ranking), so this is evidence from one campaign, not a long track record.
- **Snapshot data.** No transaction dates beyond enrollment and recency, so seasonality and customer lifetime value can't be modeled.

## Repo structure
```
data/
  marketing_campaign.csv    raw public dataset (2,240 rows)
  marketing_mart.csv        cleaned, enriched customer table (Power BI source)
sql/                        00–05, run in order
dashboard/
  marketing_analytics_dashboard.pbix
```

*Author: Jnana Deepika Boppana. Data: iFood public data analyst case dataset.*
