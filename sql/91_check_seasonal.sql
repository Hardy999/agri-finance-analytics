-- 91_check_seasonal.sql
-- Phase 5A, Step 1 checks. Run AFTER 20 and 21. Each check says what it
-- should return. A check that runs without error is not a pass; the
-- numbers have to match.

USE AgriFinance;

-- CHECK 1 - Reconciliation. Every fact_price row appears in the ratio view
-- exactly once. Expect: 37676, 37676, 0.
SELECT (SELECT COUNT(*) FROM dbo.fact_price)       AS fact_rows,
       (SELECT COUNT(*) FROM dbo.v_seasonal_ratio) AS view_rows,
       (SELECT COUNT(*) FROM (
            SELECT market_id, commodity_id, unit_id, price_type, month_start
            FROM dbo.v_seasonal_ratio
            GROUP BY market_id, commodity_id, unit_id, price_type, month_start
            HAVING COUNT(*) > 1) AS d)             AS duplicate_keys;

-- CHECK 2 - No ratio from an incomplete window. Expect: 0.
SELECT COUNT(*) AS ratios_from_short_windows
FROM dbo.v_seasonal_ratio
WHERE seasonal_ratio IS NOT NULL AND prices_in_window <> 24;

-- CHECK 3 - One ratio worked out a second, independent way.
-- Wa millet, October 2010. Instead of two 12-month windows, use the other
-- form of the same average: 13 months, April 2010 to April 2011, with the
-- two end months counted half. Read straight from fact_price, not the view.
-- Expect: by_hand and from_view equal to at least 9 decimal places.
WITH wa AS (
    SELECT f.month_start, CAST(f.price_ghs AS FLOAT) AS p
    FROM dbo.fact_price AS f
    JOIN dbo.dim_unit   AS u ON u.unit_id = f.unit_id
    WHERE f.market_id = 222 AND f.commodity_id = 73          -- Wa, Millet
      AND u.unit_name = '93 KG' AND f.price_type = 'Wholesale'
)
SELECT
    (SELECT COUNT(*) FROM wa
     WHERE month_start BETWEEN '2010-04-01' AND '2011-04-01')  AS months_found,  -- expect 13
    (SELECT p FROM wa WHERE month_start = '2010-10-01')
    / ( ( 0.5 * (SELECT p FROM wa WHERE month_start = '2010-04-01')
        + (SELECT SUM(p) FROM wa
           WHERE month_start BETWEEN '2010-05-01' AND '2011-03-01')
        + 0.5 * (SELECT p FROM wa WHERE month_start = '2011-04-01') ) / 12.0 ) AS by_hand,
    (SELECT r.seasonal_ratio FROM dbo.v_seasonal_ratio AS r
     JOIN dbo.dim_unit AS u ON u.unit_id = r.unit_id
     WHERE r.market_id = 222 AND r.commodity_id = 73 AND u.unit_name = '93 KG'
       AND r.price_type = 'Wholesale' AND r.month_start = '2010-10-01')    AS from_view;

-- CHECK 4 - Every series with all 12 months: seasonal_index averages to 1.0.
-- Expect: 0 rows.
SELECT market_id, commodity_id, unit_id, price_type, AVG(seasonal_index) AS avg_index
FROM dbo.v_seasonal_index
WHERE seasonal_index IS NOT NULL
GROUP BY market_id, commodity_id, unit_id, price_type
HAVING ABS(AVG(seasonal_index) - 1.0) > 1e-9;

-- CHECK 5 - The Wa millet index itself. 12 rows. Compare every number with
-- the independent pandas run Claude gives AFTER your prediction.
SELECT month_number, month_name, mean_ratio, seasonal_index,
       years_used, low_coverage, min_ratio, max_ratio, first_year, last_year,
       flagged_ratios
FROM dbo.v_seasonal_index
WHERE market_name = 'Wa' AND commodity_name = 'Millet'
  AND unit_name = '93 KG' AND price_type = 'Wholesale'
ORDER BY month_number;






