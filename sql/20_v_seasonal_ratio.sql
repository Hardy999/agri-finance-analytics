

USE AgriFinance;
GO
CREATE OR ALTER VIEW dbo.v_seasonal_ratio AS
WITH series AS (
    -- Every distinct series that has at least one price.
    SELECT DISTINCT market_id, commodity_id, unit_id, price_type
    FROM dbo.fact_price
),
grid AS (
    -- Every series x every month in dim_date, priced or not.
    -- WHY: the windows below count ROWS, not months. On fact_price alone a
    -- missing month simply isn't a row, so "6 rows before" would reach back
    -- 7 or 8 months without any warning. On the full grid a missing month
    -- is a row with price NULL, so 6 rows before is always 6 months before.
    -- dim_date has no gaps (2002-01 to 2026-12), which is what makes this safe.
    SELECT s.market_id, s.commodity_id, s.unit_id, s.price_type,
           d.month_start, d.calendar_year, d.month_number,
           f.price_ghs,
           f.outlier_flag, f.series_suspect, f.unit_suspect
    FROM series AS s
    CROSS JOIN dbo.dim_date AS d
    LEFT JOIN dbo.fact_price AS f          -- LEFT: keep the empty months
           ON  f.market_id    = s.market_id
           AND f.commodity_id = s.commodity_id
           AND f.unit_id      = s.unit_id
           AND f.price_type   = s.price_type
           AND f.month_start  = d.month_start
),
windows AS (
    -- PARTITION BY = restart the window for each series, so a window never
    -- reaches into another market's or another unit's prices.
    -- ROWS BETWEEN = how far the window reaches, in rows (= months, on the grid).
    -- (SQL Server 2022 also has a WINDOW clause to name these once, but only
    -- at database compatibility level 160, so they are written out in full.
    -- Window functions are standard SQL and work the same in other dialects.)
    SELECT g.*,
        -- Window A: 6 months before to 5 after (12 months).
        SUM(price_ghs) OVER (PARTITION BY market_id, commodity_id, unit_id, price_type
                             ORDER BY month_start
                             ROWS BETWEEN 6 PRECEDING AND 5 FOLLOWING) AS sum_a,
        -- COUNT(column) counts only non-NULL values, i.e. real prices.
        -- WHY WE NEED IT: SUM and AVG skip NULLs silently. A window with one
        -- missing month would still return a total, from 11 prices, with no
        -- error. The count is how we see that and refuse to use it.
        COUNT(price_ghs) OVER (PARTITION BY market_id, commodity_id, unit_id, price_type
                               ORDER BY month_start
                               ROWS BETWEEN 6 PRECEDING AND 5 FOLLOWING) AS n_a,
        -- Window B: 5 months before to 6 after (12 months).
        SUM(price_ghs) OVER (PARTITION BY market_id, commodity_id, unit_id, price_type
                             ORDER BY month_start
                             ROWS BETWEEN 5 PRECEDING AND 6 FOLLOWING) AS sum_b,
        COUNT(price_ghs) OVER (PARTITION BY market_id, commodity_id, unit_id, price_type
                               ORDER BY month_start
                               ROWS BETWEEN 5 PRECEDING AND 6 FOLLOWING) AS n_b
    FROM grid AS g
)
SELECT market_id, commodity_id, unit_id, price_type,
       month_start, calendar_year, month_number,
       price_ghs,
       -- n_a + n_b = 24 only when both windows hold 12 real prices. Reported
       -- so a NULL ratio can be explained (gap nearby, not an error).
       n_a + n_b AS prices_in_window,
       -- CAST to FLOAT: SUM of DECIMAL(12,2) comes back as DECIMAL(38,2), and
       -- dividing DECIMALs at that size makes SQL Server cut decimal places
       -- by its own rules. FLOAT keeps ~15 significant digits, enough to
       -- match pandas to 1e-9, which is how this view is checked.
       CASE WHEN n_a = 12 AND n_b = 12
            THEN (CAST(sum_a AS FLOAT) + CAST(sum_b AS FLOAT)) / 24.0
       END AS centred_ma,
       CASE WHEN n_a = 12 AND n_b = 12
            THEN CAST(price_ghs AS FLOAT)
                 / ((CAST(sum_a AS FLOAT) + CAST(sum_b AS FLOAT)) / 24.0)
       END AS seasonal_ratio,
       -- Phase 3 flags carried through, not acted on (Rule 0: flag, don't drop).
       -- KNOWN LIMIT: a flagged price still sits inside its neighbours'
       -- windows, so one bad price nudges up to 13 ratios. Wa millet has no
       -- flagged rows; revisit before cassava (series_suspect from 2019).
       outlier_flag, series_suspect, unit_suspect
FROM windows
-- Back to one row per real price: the empty grid months were only needed
-- to make the windows count months correctly. This makes the view
-- reconcile to fact_price exactly: 37,676 rows.
WHERE price_ghs IS NOT NULL;
GO