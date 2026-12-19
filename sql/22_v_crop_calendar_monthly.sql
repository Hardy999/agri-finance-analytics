-- 22_v_crop_calendar_monthly.sql
-- Phase 5A, Step 2 (part 1 of 2). One row per calendar row x calendar month:
-- how many of that month's three dekads fall in the sowing window, and how
-- many in the harvest window. 38 calendar rows x 12 months = 456 rows.
--
-- WHY THIS VIEW EXISTS
-- The calendar speaks in dekads (ten-day blocks, 36 a year); prices and
-- loans speak in months. This view is the translation, done once, so every
-- later step uses the same one.
--
-- WHY COUNTS AND NOT YES/NO (agreed 26 Nov, call 1)
-- Whether a month "counts" as a harvest month is a judgement: "any" (at
-- least 1 of its 3 dekads) or "majority" (at least 2). The two rules give
-- different months for 19 of the 38 calendar rows. Storing the count keeps
-- both rules available: Step 3 applies the rule as a setting, default "any".
-- "Any" gives the farmer the most cash months, so the mismatch figure in
-- Step 5 is a floor, not an exaggeration.
--
-- Seasons: a region with two maize seasons has two calendar rows (the season
-- is in crop_name), so it gets 2 x 12 rows here. Northern maize has only
-- "Maize (Second)": never filter the north on "South/Main".

USE AgriFinance;
GO
CREATE OR ALTER VIEW dbo.v_crop_calendar_monthly AS
WITH dekad AS (
    -- The 36 dekads of the year, written out so nothing depends on a
    -- version-specific function (GENERATE_SERIES needs compat level 160).
    SELECT d FROM (VALUES
        (1),(2),(3),(4),(5),(6),(7),(8),(9),
        (10),(11),(12),(13),(14),(15),(16),(17),(18),
        (19),(20),(21),(22),(23),(24),(25),(26),(27),
        (28),(29),(30),(31),(32),(33),(34),(35),(36)) AS t(d)
),
flagged AS (
    -- Every calendar row x every dekad: is this dekad inside each window?
    SELECT c.region_id, c.crop_id, c.crop_name, c.calendar_source,
           k.d,
           -- Dekads 1-3 -> month 1, 4-6 -> 2, ... 34-36 -> 12.
           -- T-SQL TRAP: an INT divided by an INT gives an INT (the fraction
           -- is cut off), which is exactly what we want here: (34-1)/3 = 11.
           -- In other dialects (DuckDB, PostgreSQL with /, Python 3) the same
           -- line can return 11.0 or 10.67; there you'd write integer
           -- division explicitly.
           (k.d - 1) / 3 + 1 AS month_number,
           -- A window either runs forward (13 -> 16) or wraps past 31 Dec
           -- (34 -> 1). Forward: the dekad is between start and end. Wrapped:
           -- the dekad is at or after the start OR at or before the end.
           -- Without the second case, 34 -> 1 would match NO dekad at all,
           -- silently, because nothing is >= 34 and <= 1 at once.
           CASE WHEN c.sos_s <= c.sos_e
                THEN CASE WHEN k.d BETWEEN c.sos_s AND c.sos_e THEN 1 ELSE 0 END
                ELSE CASE WHEN k.d >= c.sos_s OR k.d <= c.sos_e THEN 1 ELSE 0 END
           END AS in_sowing,
           CASE WHEN c.eos_s <= c.eos_e
                THEN CASE WHEN k.d BETWEEN c.eos_s AND c.eos_e THEN 1 ELSE 0 END
                ELSE CASE WHEN k.d >= c.eos_s OR k.d <= c.eos_e THEN 1 ELSE 0 END
           END AS in_harvest
    FROM dbo.dim_crop_calendar AS c
    CROSS JOIN dekad AS k
)
SELECT f.region_id, r.region_name,
       f.crop_id,  cr.crop_name AS crop,      -- 'millet'
       f.crop_name AS season_label,          -- 'Millet', 'Maize (Second)'
       f.calendar_source,                    -- 'observed' / 'borrowed: ...'
       f.month_number,
       CHOOSE(f.month_number, 'Jan','Feb','Mar','Apr','May','Jun',
                              'Jul','Aug','Sep','Oct','Nov','Dec') AS month_name,
       SUM(f.in_sowing)  AS sowing_dekads,   -- 0-3
       SUM(f.in_harvest) AS harvest_dekads   -- 0-3
FROM flagged AS f
JOIN dbo.dim_region AS r  ON r.region_id = f.region_id
JOIN dbo.dim_crop   AS cr ON cr.crop_id  = f.crop_id
GROUP BY f.region_id, r.region_name, f.crop_id, cr.crop_name,
         f.crop_name, f.calendar_source, f.month_number;
GO