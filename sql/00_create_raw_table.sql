/* ============================================================================
   Multi-Channel Marketing Campaign Performance & Customer Segmentation
   SQL spine  --  PostgreSQL version
   Source: iFood marketing dataset (2,240 customers)
   ----------------------------------------------------------------------------
   HOW TO RUN (pgAdmin):
     1. Run STEP 0 below to create the empty raw_customers table.
     2. Load marketing_campaign.csv into raw_customers
        (pgAdmin: right-click the table > Import/Export Data > select the CSV,
         Header = Yes, Delimiter = comma, NULL string = leave blank).
        Or with psql:  \copy raw_customers FROM 'data/marketing_campaign.csv' WITH (FORMAT csv, HEADER true, NULL '');
     3. Run everything from STEP 1 onward.
   ========================================================================== */

/* ---------------------------------------------------------------------------
   STEP 0 : define the raw table (Postgres needs the schema before loading)
   Columns are in the SAME ORDER as the CSV. Income is numeric and Dt_Customer
   is a real date. Blank incomes load as NULL (via the NULL '' import option).
--------------------------------------------------------------------------- */
-- The CSV stores dates as DD-MM-YYYY, so tell Postgres to read them day-first.
SET datestyle = 'ISO, DMY';

DROP TABLE IF EXISTS raw_customers CASCADE;
CREATE TABLE raw_customers (
    ID                  integer,
    Year_Birth          integer,
    Education           text,
    Marital_Status      text,
    Income              numeric,
    Kidhome             integer,
    Teenhome            integer,
    Dt_Customer         date,
    Recency             integer,
    MntWines            integer,
    MntFruits           integer,
    MntMeatProducts     integer,
    MntFishProducts     integer,
    MntSweetProducts    integer,
    MntGoldProds        integer,
    NumDealsPurchases   integer,
    NumWebPurchases     integer,
    NumCatalogPurchases integer,
    NumStorePurchases   integer,
    NumWebVisitsMonth   integer,
    AcceptedCmp3        integer,
    AcceptedCmp4        integer,
    AcceptedCmp5        integer,
    AcceptedCmp1        integer,
    AcceptedCmp2        integer,
    Complain            integer,
    Z_CostContact       integer,
    Z_Revenue           integer,
    Response            integer
);

SELECT count(*) FROM raw_customers;

/* >>> LOAD THE CSV INTO raw_customers NOW (see instructions at top) <<<
   Then continue below. */

