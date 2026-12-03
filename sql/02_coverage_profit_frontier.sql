/* ============================================================================
   UPGRADE #1 — COVERAGE vs PROFIT FRONTIER
   ----------------------------------------------------------------------------
   Question answered:
     "If we contact the most promising customers first, how far down the list
      should the next campaign go before it stops making money?"
   Method:
     - Rank every customer using ONLY information available before the latest
       campaign: prior campaigns accepted, then RFM recency score, then RFM
       monetary score (ties broken by customer_id).
     - Walk down the ranked list. At each depth:
         net profit = responders x 11 (revenue per acceptance)
                    - contacts   x  3 (cost per contact)
   Views:
     v_contact_ranking           one row per customer, in contact order, with
                                 running responders and running profit
                                 (also used by sensitivity_postgres.sql)
     v_coverage_profit_frontier  the curve in 1% steps (Power BI line chart)
     v_frontier_decision_points  peak profit, deepest profitable depth, blanket
   Result:
     - Profit peaks at +844 at the top 12.5% of the list (276 customers)
     - Still profitable down to ~46% of customers (break-even response 27.3%)
     - Blanket send to 100% loses 2,973
   Run AFTER build_marts_postgres.sql, BEFORE validation/sensitivity scripts.
   ========================================================================== */
DROP VIEW IF EXISTS v_frontier_decision_points;
DROP VIEW IF EXISTS v_coverage_profit_frontier;
DROP VIEW IF EXISTS v_contact_ranking CASCADE;

CREATE VIEW v_contact_ranking AS
WITH base AS (
    SELECT customer_id, Response, r_score, m_score,
           (AcceptedCmp1+AcceptedCmp2+AcceptedCmp3+AcceptedCmp4+AcceptedCmp5) AS prior_accepts
    FROM mart_customer
), ranked AS (
    SELECT b.*,
           ROW_NUMBER() OVER (ORDER BY prior_accepts DESC, r_score DESC, m_score DESC, customer_id) AS rnk,
           COUNT(*) OVER () AS n
    FROM base b
)
SELECT r.*,
       SUM(Response) OVER (ORDER BY rnk)                    AS cum_responders,
       SUM(Response) OVER (ORDER BY rnk) * 11 - rnk * 3     AS cum_profit
FROM ranked r;

CREATE VIEW v_coverage_profit_frontier AS
SELECT d.depth_pct,
       c.rnk                                                     AS contacts,
       c.cum_responders                                          AS responders,
       ROUND(100.0 * c.cum_responders / c.rnk, 1)                AS response_rate_pct,
       ROUND(100.0 * c.cum_responders /
             (SELECT SUM(Response) FROM mart_customer), 1)       AS pct_of_all_responders,
       c.cum_profit                                              AS net_profit
FROM generate_series(1, 100) AS d(depth_pct)
JOIN v_contact_ranking c ON c.rnk = CEIL(d.depth_pct / 100.0 * c.n)
ORDER BY d.depth_pct;

CREATE VIEW v_frontier_decision_points AS
SELECT * FROM (
  SELECT 'Peak profit' AS decision_point, rnk AS contacts,
         ROUND(100.0 * rnk / n, 1) AS depth_pct, cum_responders AS responders,
         ROUND(100.0 * cum_responders / rnk, 1) AS response_rate_pct, cum_profit AS net_profit
  FROM v_contact_ranking ORDER BY cum_profit DESC, rnk LIMIT 1) p
UNION ALL
SELECT * FROM (
  SELECT 'Deepest profitable depth', rnk, ROUND(100.0 * rnk / n, 1), cum_responders,
         ROUND(100.0 * cum_responders / rnk, 1), cum_profit
  FROM v_contact_ranking WHERE cum_profit > 0 ORDER BY rnk DESC LIMIT 1) d
UNION ALL
SELECT 'Blanket send (100%)', rnk, 100.0, cum_responders,
       ROUND(100.0 * cum_responders / rnk, 1), cum_profit
FROM v_contact_ranking WHERE rnk = n;

SELECT * FROM v_frontier_decision_points;
