/* ============================================================================
   UPGRADE #4 — CORRECTED CHANNEL MIX
   ----------------------------------------------------------------------------
   Problem: the original 4-way split (Store/Web/Catalog/Deals) double-counts.
     NumWebPurchases / NumCatalogPurchases / NumStorePurchases = purchases by
       LOCATION (where the purchase happened).
     NumDealsPurchases = purchases made WITH A DISCOUNT (a "how", not a "where").
     A discounted purchase still happens via web/catalog/store, so summing all
     four counts those transactions twice and inflates the denominator
     (32,940 vs the true 27,798 location-based purchases).

   Fix:
     - v_channel_corrected  -> channel mix on the 3 true location channels only
     - v_discount_penetration -> deals reported separately as a behavior metric

   Verified in-data: deal purchases exceed a customer's total location purchases
   in only 3 of 2,212 rows, consistent with deals being a subset attribute.
   ========================================================================== */

DROP VIEW IF EXISTS v_channel_corrected;
CREATE VIEW v_channel_corrected AS
WITH t AS (
    SELECT SUM(web_purchases)     AS web,
           SUM(catalog_purchases) AS catalog,
           SUM(store_purchases)   AS store
    FROM mart_customer
)
SELECT 'Store'   AS channel, store   AS purchases,
       ROUND(100.0*store  /(web+catalog+store),1) AS pct_of_purchases FROM t
UNION ALL
SELECT 'Web',     web,     ROUND(100.0*web    /(web+catalog+store),1) FROM t
UNION ALL
SELECT 'Catalog', catalog, ROUND(100.0*catalog/(web+catalog+store),1) FROM t
ORDER BY purchases DESC;

DROP VIEW IF EXISTS v_discount_penetration;
CREATE VIEW v_discount_penetration AS
SELECT
    SUM(deals_purchases)                                                   AS discounted_purchases,
    SUM(web_purchases+catalog_purchases+store_purchases)                   AS location_purchases,
    ROUND(100.0*SUM(deals_purchases)
          /SUM(web_purchases+catalog_purchases+store_purchases),1)         AS pct_purchases_with_discount
FROM mart_customer;



SELECT * FROM v_channel_corrected;