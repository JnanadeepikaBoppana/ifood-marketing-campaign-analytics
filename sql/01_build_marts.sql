/* Run AFTER 00_create_raw_table.sql and loading data/marketing_campaign.csv into raw_customers. */

/* ---------------------------------------------------------------------------
   STEP 1 : STAGING -- clean + enrich, one row per customer
   Cleaning decisions:
     - Drop 24 rows with missing Income (loaded as NULL)
     - Drop 1 extreme Income outlier (~$666k) and any age > 100
     - Collapse junk Marital_Status values (Absurd/YOLO/Alone) into 'Single'
     - Reference year 2014 (latest signup) used for Age and tenure
--------------------------------------------------------------------------- */
DROP TABLE IF EXISTS stg_customers CASCADE;
CREATE TABLE stg_customers AS
SELECT
    ID                                              AS customer_id,
    (2014 - Year_Birth)                             AS age,
    Education                                       AS education,
    CASE
        WHEN Marital_Status IN ('Married','Together') THEN 'Partnered'
        ELSE 'Single'
    END                                             AS marital_group,
    Income                                          AS income,
    (Kidhome + Teenhome)                            AS children,
    Dt_Customer                                     AS enrolled_date,
    (2014 - EXTRACT(YEAR FROM Dt_Customer))::int    AS tenure_years,
    Recency                                         AS recency_days,

    /* spend */
    MntWines + MntFruits + MntMeatProducts
      + MntFishProducts + MntSweetProducts + MntGoldProds   AS total_spend,
    MntWines        AS spend_wines,
    MntMeatProducts AS spend_meat,

    /* purchases by channel */
    NumWebPurchases       AS web_purchases,
    NumCatalogPurchases   AS catalog_purchases,
    NumStorePurchases     AS store_purchases,
    NumDealsPurchases     AS deals_purchases,
    (NumWebPurchases + NumCatalogPurchases
       + NumStorePurchases + NumDealsPurchases)   AS total_purchases,
    NumWebVisitsMonth     AS web_visits_month,

    /* campaigns: 5 prior + the 6th ('Response') */
    AcceptedCmp1 + AcceptedCmp2 + AcceptedCmp3
      + AcceptedCmp4 + AcceptedCmp5 + Response      AS campaigns_accepted,
    AcceptedCmp1, AcceptedCmp2, AcceptedCmp3,
    AcceptedCmp4, AcceptedCmp5, Response
FROM raw_customers
WHERE Income IS NOT NULL          -- drop blank incomes
  AND Income < 600000             -- drop the ~$666k outlier
  AND (2014 - Year_Birth) <= 100; -- drop impossible ages

/* ---------------------------------------------------------------------------
   STEP 2 : MART -- RFM segmentation
   R = recency (fewer days = better, so reverse the score)
   F = frequency (total purchases)   M = monetary (total spend)
   Each scored 1-5 by quintile (NTILE), then bucketed into named segments.
--------------------------------------------------------------------------- */
DROP TABLE IF EXISTS mart_customer CASCADE;
CREATE TABLE mart_customer AS
WITH scored AS (
    SELECT *,
        6 - NTILE(5) OVER (ORDER BY recency_days, customer_id)      AS r_score,  -- reversed
        NTILE(5)     OVER (ORDER BY total_purchases, customer_id)    AS f_score,
        NTILE(5)     OVER (ORDER BY total_spend, customer_id)        AS m_score
    FROM stg_customers
)
SELECT *,
    (f_score + m_score) / 2.0                           AS fm_score,
    CASE
        WHEN r_score >= 4 AND (f_score + m_score) >= 8 THEN 'Champions'
        WHEN r_score >= 3 AND (f_score + m_score) >= 6 THEN 'Loyal'
        WHEN r_score >= 4 AND (f_score + m_score) <= 5 THEN 'Promising / New'
        WHEN r_score <= 2 AND (f_score + m_score) >= 6 THEN 'At Risk'
        ELSE 'Hibernating / Low-Value'
    END                                                AS rfm_segment,
    CASE
        WHEN m_score >= 4 THEN 'High'
        WHEN m_score >= 2 THEN 'Medium'
        ELSE 'Low'
    END                                                AS value_tier
FROM scored;

/* ---------------------------------------------------------------------------
   STEP 3 : CHANNEL PERFORMANCE
--------------------------------------------------------------------------- */
DROP VIEW IF EXISTS v_channel_performance;
CREATE VIEW v_channel_performance AS
WITH totals AS (
    SELECT
        SUM(web_purchases)     AS web,
        SUM(catalog_purchases) AS catalog,
        SUM(store_purchases)   AS store,
        SUM(deals_purchases)   AS deals
    FROM mart_customer
)
SELECT 'Store'   AS channel, store   AS purchases,
       ROUND(100.0*store  /(web+catalog+store+deals),1) AS pct_of_purchases FROM totals
UNION ALL
SELECT 'Web',     web,     ROUND(100.0*web    /(web+catalog+store+deals),1) FROM totals
UNION ALL
SELECT 'Catalog', catalog, ROUND(100.0*catalog/(web+catalog+store+deals),1) FROM totals
UNION ALL
SELECT 'Deals',   deals,   ROUND(100.0*deals  /(web+catalog+store+deals),1) FROM totals
ORDER BY purchases DESC;

/* ---------------------------------------------------------------------------
   STEP 4 : CAMPAIGN PERFORMANCE (ROI)
   Everyone was contacted, so contacts = customer count.
   cost = 3 per contact ; revenue = 11 per acceptance.
   profit = 11*accepts - 3*contacts ; roi = profit / cost
--------------------------------------------------------------------------- */
DROP VIEW IF EXISTS v_campaign_performance;
CREATE VIEW v_campaign_performance AS
WITH base AS (SELECT COUNT(*)::numeric AS contacts FROM mart_customer)
SELECT 'Cmp1 (Prior)' AS campaign, SUM(AcceptedCmp1) AS accepts, b.contacts,
       ROUND(100.0*SUM(AcceptedCmp1)/b.contacts,1)            AS accept_rate_pct,
       11*SUM(AcceptedCmp1) - 3*b.contacts                    AS profit,
       ROUND((11*SUM(AcceptedCmp1) - 3*b.contacts)/(3*b.contacts),2) AS roi
FROM mart_customer, base b GROUP BY b.contacts
UNION ALL
SELECT 'Cmp2 (Prior)', SUM(AcceptedCmp2), b.contacts,
       ROUND(100.0*SUM(AcceptedCmp2)/b.contacts,1),
       11*SUM(AcceptedCmp2)-3*b.contacts,
       ROUND((11*SUM(AcceptedCmp2)-3*b.contacts)/(3*b.contacts),2)
FROM mart_customer, base b GROUP BY b.contacts
UNION ALL
SELECT 'Cmp3 (Prior)', SUM(AcceptedCmp3), b.contacts,
       ROUND(100.0*SUM(AcceptedCmp3)/b.contacts,1),
       11*SUM(AcceptedCmp3)-3*b.contacts,
       ROUND((11*SUM(AcceptedCmp3)-3*b.contacts)/(3*b.contacts),2)
FROM mart_customer, base b GROUP BY b.contacts
UNION ALL
SELECT 'Cmp4 (Prior)', SUM(AcceptedCmp4), b.contacts,
       ROUND(100.0*SUM(AcceptedCmp4)/b.contacts,1),
       11*SUM(AcceptedCmp4)-3*b.contacts,
       ROUND((11*SUM(AcceptedCmp4)-3*b.contacts)/(3*b.contacts),2)
FROM mart_customer, base b GROUP BY b.contacts
UNION ALL
SELECT 'Cmp5 (Prior)', SUM(AcceptedCmp5), b.contacts,
       ROUND(100.0*SUM(AcceptedCmp5)/b.contacts,1),
       11*SUM(AcceptedCmp5)-3*b.contacts,
       ROUND((11*SUM(AcceptedCmp5)-3*b.contacts)/(3*b.contacts),2)
FROM mart_customer, base b GROUP BY b.contacts
UNION ALL
SELECT 'Cmp6 (Latest)', SUM(Response), b.contacts,
       ROUND(100.0*SUM(Response)/b.contacts,1),
       11*SUM(Response)-3*b.contacts,
       ROUND((11*SUM(Response)-3*b.contacts)/(3*b.contacts),2)
FROM mart_customer, base b GROUP BY b.contacts
ORDER BY accept_rate_pct DESC;

/* ---------------------------------------------------------------------------
   STEP 5 : SEGMENT SUMMARY
--------------------------------------------------------------------------- */
DROP VIEW IF EXISTS v_segment_summary;
CREATE VIEW v_segment_summary AS
SELECT
    rfm_segment,
    COUNT(*)                                   AS customers,
    ROUND(100.0*COUNT(*)/(SELECT COUNT(*) FROM mart_customer),1) AS pct_customers,
    ROUND(AVG(total_spend),0)                  AS avg_spend,
    SUM(total_spend)                           AS total_spend,
    ROUND(100.0*SUM(total_spend)/(SELECT SUM(total_spend) FROM mart_customer),1) AS pct_revenue,
    ROUND(AVG(income),0)                       AS avg_income,
    ROUND(100.0*AVG(CASE WHEN campaigns_accepted>0 THEN 1 ELSE 0 END),1) AS pct_ever_accepted
FROM mart_customer
GROUP BY rfm_segment
ORDER BY total_spend DESC;

/* ---------------------------------------------------------------------------
   STEP 6 : SEGMENT x CHANNEL (avg purchases per customer)
--------------------------------------------------------------------------- */
DROP VIEW IF EXISTS v_segment_channel;
CREATE VIEW v_segment_channel AS
SELECT
    rfm_segment,
    ROUND(AVG(web_purchases),1)     AS avg_web,
    ROUND(AVG(catalog_purchases),1) AS avg_catalog,
    ROUND(AVG(store_purchases),1)   AS avg_store,
    ROUND(AVG(deals_purchases),1)   AS avg_deals,
    SUM(total_spend)                AS segment_revenue
FROM mart_customer
GROUP BY rfm_segment
ORDER BY segment_revenue DESC;

SELECT count(*) FROM raw_customers;
SELECT count(*) FROM stg_customers;
SELECT count(*) FROM mart_customer;

SELECT * FROM v_channel_performance;
SELECT * FROM v_campaign_performance;
SELECT * FROM v_segment_summary;
SELECT * FROM v_segment_channel;