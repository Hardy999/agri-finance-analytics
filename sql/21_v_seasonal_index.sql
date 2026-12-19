

USE AgriFinance;
GO
CREATE OR ALTER VIEW dbo.v_seasonal_index AS
WITH by_month AS (
    SELECT r.market_id, r.commodity_id, r.unit_id, r.price_type,
           r.month_number,
           AVG(r.seasonal_ratio) AS mean_ratio,
           -- Each series has at most one price per month, so one ratio per
           -- calendar month per year: this count IS the number of years.
           COUNT(*)              AS years_used,
           MIN(r.seasonal_ratio) AS min_ratio,
           MAX(r.seasonal_ratio) AS max_ratio,
           MIN(r.calendar_year)  AS first_year,
           MAX(r.calendar_year)  AS last_year,
           -- Ratios whose own price carries a Phase 3 flag. Counted, not removed.
           SUM(CASE WHEN r.outlier_flag = 1 OR r.series_suspect = 1
                         OR r.unit_suspect = 1 THEN 1 ELSE 0 END) AS flagged_ratios
    FROM dbo.v_seasonal_ratio AS r
    -- Only months that have a ratio. A month whose every window had a gap
    -- produces no row at all, and the normalisation below notices that.
    WHERE r.seasonal_ratio IS NOT NULL
    GROUP BY r.market_id, r.commodity_id, r.unit_id, r.price_type, r.month_number
),
normalised AS (
    SELECT b.*,
           -- JUDGEMENT CALL: the 12 monthly means don't come out averaging
           -- exactly 1.0 (different years sit behind each month). The usual
           -- practice is to rescale them so they do, so "1.0" means "an
           -- average month" and above/below reads cleanly. Rescaling only
           -- makes sense with all 12 months present, otherwise the average
           -- is of fewer months and means something different, so the
           -- index is left NULL for series missing any month.
           -- Both columns are kept: mean_ratio (as measured) and
           -- seasonal_index (rescaled). The rescale is a derived value.
           AVG(b.mean_ratio) OVER (PARTITION BY b.market_id, b.commodity_id,
                                                b.unit_id, b.price_type) AS avg_of_months,
           COUNT(*)          OVER (PARTITION BY b.market_id, b.commodity_id,
                                                b.unit_id, b.price_type) AS months_present
    FROM by_month AS b
)
SELECT n.market_id,    m.market_name,
       n.commodity_id, c.commodity_name,
       n.unit_id,      u.unit_name,
       n.price_type,
       n.month_number,
       -- CHOOSE(i, ...) returns the i-th item; T-SQL only. Elsewhere: CASE.
       CHOOSE(n.month_number, 'Jan','Feb','Mar','Apr','May','Jun',
                              'Jul','Aug','Sep','Oct','Nov','Dec') AS month_name,
       n.mean_ratio,
       CASE WHEN n.months_present = 12
            THEN n.mean_ratio / n.avg_of_months END AS seasonal_index,
       n.years_used,
       -- 1 = fewer than 5 years behind this month: show it, don't trust it alone.
       CASE WHEN n.years_used < 5 THEN 1 ELSE 0 END AS low_coverage,
       n.min_ratio, n.max_ratio,
       n.first_year, n.last_year,
       n.months_present,
       n.flagged_ratios
FROM normalised AS n
JOIN dbo.dim_market    AS m ON m.market_id    = n.market_id
JOIN dbo.dim_commodity AS c ON c.commodity_id = n.commodity_id
JOIN dbo.dim_unit      AS u ON u.unit_id      = n.unit_id;
GO


