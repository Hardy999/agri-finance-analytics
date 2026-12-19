-- 93_check_index_calendar.sql
-- Phase 5A, Step 2 checks for v_index_calendar. Run AFTER 23.

USE AgriFinance;

-- CHECK 1 - Nothing lost. Every row of the price index appears in the
-- joined view at least once. Expect: the two numbers equal, missing = 0.
SELECT (SELECT COUNT(*) FROM dbo.v_seasonal_index) AS index_rows,
       (SELECT COUNT(*) FROM (
            SELECT DISTINCT market_id, commodity_id, unit_id, price_type, month_number
            FROM dbo.v_index_calendar) AS x)        AS index_rows_in_view,
       (SELECT COUNT(*) FROM dbo.v_seasonal_index AS i
        WHERE NOT EXISTS (SELECT 1 FROM dbo.v_index_calendar AS v
                          WHERE v.market_id = i.market_id AND v.commodity_id = i.commodity_id
                            AND v.unit_id = i.unit_id AND v.price_type = i.price_type
                            AND v.month_number = i.month_number)) AS missing;

-- CHECK 2 - Nothing multiplied beyond the seasons. Expected size worked out
-- a second way, from dim_crop_calendar directly (not from the monthly view):
-- each index row x (number of seasons for its region and crop, or 1 if none).
-- Expect: expected_rows = view_rows.
WITH seasons AS (
    SELECT region_id, crop_id, COUNT(*) AS n_seasons
    FROM dbo.dim_crop_calendar
    GROUP BY region_id, crop_id
)
SELECT (SELECT SUM(ISNULL(s.n_seasons, 1))
        FROM dbo.v_seasonal_index AS i
        JOIN dbo.dim_market    AS m ON m.market_id = i.market_id
        JOIN dbo.dim_commodity AS c ON c.commodity_id = i.commodity_id
        LEFT JOIN seasons AS s ON s.region_id = m.region_id AND s.crop_id = c.crop_id
       ) AS expected_rows,
       (SELECT COUNT(*) FROM dbo.v_index_calendar) AS view_rows;
-- (ISNULL is T-SQL with two arguments; COALESCE is the standard version and
--  takes any number. Same result here.)

-- CHECK 3 - What the unmatched rows are. Read the counts; no expected value.
-- 'no calendar row' is two different things, so don't read it as one:
--   southern millet / sorghum / rice: consuming markets (Phase 3), no
--   harvest there to have a calendar for;
--   yam outside the four southern calendar regions (e.g. Kintampo,
--   Techiman) and cassava in Wa: places that DO grow the crop, where the
--   source calendar has no row. A coverage gap in the source, not a fact.
SELECT calendar_status, COUNT(*) AS view_rows,
       COUNT(DISTINCT CONCAT(market_id, '|', commodity_id, '|', unit_id, '|', price_type)) AS series
FROM dbo.v_index_calendar
GROUP BY calendar_status
ORDER BY calendar_status;

-- CHECK 4 - Wa millet (your prediction: how many rows, and what calendar
-- columns does November show?).
SELECT month_name, seasonal_index, season_label, sowing_dekads, harvest_dekads, calendar_status
FROM dbo.v_index_calendar
WHERE market_name = 'Wa' AND commodity_name = 'Millet'
  AND unit_name = '93 KG' AND price_type = 'Wholesale'
ORDER BY month_number;

-- CHECK 5 - A two-season series (your prediction: rows per month).
SELECT month_name, season_label, seasonal_index, harvest_dekads, calendar_status
FROM dbo.v_index_calendar
WHERE market_name = 'Kumasi' AND commodity_name = 'Maize'
  AND price_type = 'Wholesale'
ORDER BY month_number, season_label;