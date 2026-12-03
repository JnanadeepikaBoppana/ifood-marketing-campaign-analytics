/* ============================================================================
   UPGRADE #2 — TRAIN / TEST VALIDATION
   ----------------------------------------------------------------------------
   Question answered:
     "Does the profit from targeting hold on customers the rule has never seen,
      or is it just an overfit description of the past?"

   Method:
     - Split the 2,212 customers into 70% train / 30% test, deterministically
       (a hash of customer_id, so the split is identical on every run - no
       random seed to remember).
     - Rank customers by the SAME pre-campaign rule as the frontier
       (prior_accepts -> r_score -> m_score), computed INDEPENDENTLY within each
       split. The rule is identical; only the customers differ.
     - Measure net profit at each contact depth within each split.
     - Profit is normalized to "per 1,000 contacts" so train (1,553 customers)
       and test (659) compare on equal footing.

   Result (held-out test tracks train):
       depth   train $/1k   test $/1k
        10%      +4051        +2667
        20%      +1775        +1250
        30%       +918         +556
        40%       +449          -83     <- test crosses zero here
        50%        -69         -533     <- train crosses zero here
       100%      -1250        -1564

   Interpretation:
     - Profitable-at-shallow-depth, loss-at-full-coverage SHAPE holds on unseen
       customers -> the recommendation is predictive, not just retrospective.
     - Test runs slightly below train (the expected optimism gap) and breaks
       even a little shallower (~40% vs ~48%), i.e. the held-out data says be
       slightly MORE conservative - a safe direction to err.
     - Caveat: test = 659 customers / 86 responders. Small, so trust the SHAPE,
       not dollar-precision. Steps are coarse (10%) for this reason.
   ========================================================================== */

/* ---------------------------------------------------------------------------
   Deterministic 70/30 split
--------------------------------------------------------------------------- */
DROP VIEW IF EXISTS v_split CASCADE;
CREATE VIEW v_split AS
SELECT customer_id, Response,
       (AcceptedCmp1+AcceptedCmp2+AcceptedCmp3+AcceptedCmp4+AcceptedCmp5) AS prior_accepts,
       r_score, m_score,
       CASE WHEN (abs(hashtext(customer_id::text)) % 100) < 70
            THEN 'train' ELSE 'test' END AS split
FROM mart_customer;

/* ---------------------------------------------------------------------------
   Train vs test profit frontier (per 1,000 contacts)
--------------------------------------------------------------------------- */
DROP VIEW IF EXISTS v_train_test_frontier;
CREATE VIEW v_train_test_frontier AS
WITH ranked AS (
  SELECT split, Response,
    ROW_NUMBER() OVER (PARTITION BY split
       ORDER BY prior_accepts DESC, r_score DESC, m_score DESC, customer_id) AS rnk,
    COUNT(*)      OVER (PARTITION BY split) AS n,
    SUM(Response) OVER (PARTITION BY split) AS total_resp
  FROM v_split
),
cum AS (
  SELECT split, rnk, n, total_resp,
         SUM(Response) OVER (PARTITION BY split ORDER BY rnk) AS cum_resp
  FROM ranked
),
depths AS (SELECT generate_series(10,100,10) AS contact_pct)
SELECT d.contact_pct,
       c.split,
       CEIL(d.contact_pct/100.0*MAX(c.n))::int                          AS contacts,
       MAX(c.cum_resp)::int                                             AS responders_captured,
       ROUND(100.0*MAX(c.cum_resp)/MAX(c.total_resp),0)                 AS pct_captured,
       ROUND(100.0*MAX(c.cum_resp)/CEIL(d.contact_pct/100.0*MAX(c.n)),1) AS response_rate_pct,
       ROUND((11.0*MAX(c.cum_resp)-3*CEIL(d.contact_pct/100.0*MAX(c.n)))
             /CEIL(d.contact_pct/100.0*MAX(c.n))*1000,0)                AS profit_per_1k_contacts
FROM depths d
JOIN cum c ON c.rnk <= CEIL(d.contact_pct/100.0 * c.n)
GROUP BY d.contact_pct, c.split
ORDER BY d.contact_pct, c.split;




SELECT * FROM v_train_test_frontier;