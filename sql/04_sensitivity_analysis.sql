/* ============================================================================
   UPGRADE #3 — SENSITIVITY ANALYSIS
   ----------------------------------------------------------------------------
   Question answered:
     "The 27.3% break-even depends on assumed cost per contact (3) and margin
      per response (11). If a skeptic says both are too optimistic, does the
      'target, don't blanket-send' recommendation still hold?"

   Four scenarios:
     A. Baseline                cost 3.0   revenue 11.0
     B. Cost +30%               cost 3.9   revenue 11.0
     C. Margin -20%             cost 3.0   revenue  8.8
     D. Both (worst case)       cost 3.9   revenue  8.8

   For each, using the SAME pre-campaign ranking as the frontier, we report:
     - break-even response rate  = cost / revenue
     - max profitable depth      = deepest contact % that still yields profit
     - peak profit and where it occurs

   Result:
       scenario      break-even   max profitable depth   peak profit
       A. Baseline      27.3%            46%                +844
       B. Cost +30%     35.5%            28%                +647
       C. Margin -20%   34.1%            32%                +543
       D. Both          44.3%            18%                +354

   Interpretation (the takeaway that makes the recommendation credible):
     - Targeting stays PROFITABLE in every scenario - even cost +30% AND
       margin -20% together still nets +354.
     - What the assumptions change is HOW SELECTIVE to be (top 46% -> top 18%),
       not WHETHER to target. The direction is robust; only the dial moves.
     - There is no scenario in this range where blanket-sending wins.
   ========================================================================== */

DROP VIEW IF EXISTS v_sensitivity_analysis;
CREATE VIEW v_sensitivity_analysis AS
WITH ranked AS (
  SELECT Response,
    ROW_NUMBER() OVER (ORDER BY prior_accepts DESC, r_score DESC, m_score DESC, customer_id) AS rnk,
    COUNT(*) OVER () AS n, SUM(Response) OVER () AS total_resp
  FROM v_contact_ranking
),
cum AS (SELECT rnk, n, total_resp, SUM(Response) OVER (ORDER BY rnk) AS cum_resp FROM ranked),
scen AS (
  SELECT * FROM (VALUES
    ('A. Baseline (cost 3, rev 11)',      3.0, 11.0),
    ('B. Cost +30% (3.9, rev 11)',        3.9, 11.0),
    ('C. Margin -20% (cost 3, rev 8.8)',  3.0, 8.8),
    ('D. Both: cost +30% & margin -20%',  3.9, 8.8)
  ) AS s(scenario, cost, rev)
),
eval AS (
  SELECT s.scenario, s.cost, s.rev,
         ROUND(100.0*s.cost/s.rev,1) AS breakeven_resp_rate,
         c.rnk, c.n, (s.rev*c.cum_resp - s.cost*c.rnk) AS profit
  FROM cum c CROSS JOIN scen s
)
SELECT scenario,
       MAX(breakeven_resp_rate) AS breakeven_resp_pct,
       (SELECT ROUND(100.0*MAX(rnk)/MAX(e2.n),0) FROM eval e2
          WHERE e2.scenario=e.scenario AND e2.profit>0)          AS max_profitable_depth_pct,
       (SELECT MAX(rnk) FROM eval e2
          WHERE e2.scenario=e.scenario AND e2.profit>0)          AS max_profitable_contacts,
       (SELECT MAX(profit)::int FROM eval e3
          WHERE e3.scenario=e.scenario)                          AS peak_profit,
       (SELECT ROUND(100.0*rnk/n,1) FROM eval e4
          WHERE e4.scenario=e.scenario ORDER BY profit DESC LIMIT 1) AS peak_at_depth_pct
FROM eval e
GROUP BY scenario
ORDER BY scenario;



SELECT * FROM v_sensitivity_analysis;