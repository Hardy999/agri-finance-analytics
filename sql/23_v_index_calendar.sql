-- 23_v_index_calendar.sql
-- Phase 5A, Step 2 (part 2 of 2). The seasonal price index with the crop
-- calendar beside it: for each series and calendar month, how dear that
-- month usually is AND whether it is a sowing or harvest month there.
--
-- HOW THE TWO MEET
-- Nothing points from a price to a calendar row (SCHEMA.md). They meet on
-- two things together:
--   region: series -> dim_market.region_id    = calendar.region_id
--   crop:   series -> dim_commodity.crop_id   = calendar.crop_id
-- plus the month. Both are needed: region alone would give Wa millet the
-- Upper West SORGHUM calendar too; crop alone would give it Tamale's.
--
-- GRAIN (agreed 26 Nov, call 3, option a): one row per series x month x
-- SEASON. A crop with two seasons in a region (southern maize: Main and
-- Second) gets two rows for every month, one per season, each labelled.
-- RULE FOR ANYONE USING THIS VIEW: pick a season before summing or
-- averaging anything, or every month of a two-season series counts twice.
-- One-season series (all northern crops, incl. Wa millet) have one row.
--
-- UNMATCHED SERIES ARE KEPT (agreed 26 Nov, call 2). LEFT JOIN, not JOIN:
-- an inner join would drop every series with no calendar row, with no
-- error and no count. calendar_status says why a row has no calendar:
--   'not a project crop'  - commodity maps to no crop (onions, eggs...)
--   'no calendar row'     - a project crop, but no calendar for that
--                           region (e.g. millet in Kumasi: a consuming
--                           market, Phase 3 finding, not a gap)
--   'observed' / 'borrowed: ...' - matched; borrowed rows stay labelled.

USE AgriFinance;
GO
CREATE OR ALTER VIEW dbo.v_index_calendar AS
SELECT i.market_id, i.market_name, m.region_id,
       i.commodity_id, i.commodity_name, c.crop_id,
       i.unit_id, i.unit_name, i.price_type,
       i.month_number, i.month_name,
       -- From the price index (Step 1).
       i.mean_ratio, i.seasonal_index, i.years_used, i.low_coverage,
       -- From the calendar (Step 2, part 1). NULL when unmatched.
       cal.season_label,
       cal.sowing_dekads,
       cal.harvest_dekads,
       CASE WHEN c.crop_id IS NULL       THEN 'not a project crop'
            WHEN cal.region_id IS NULL   THEN 'no calendar row'
            ELSE cal.calendar_source END AS calendar_status
FROM dbo.v_seasonal_index AS i
JOIN dbo.dim_market    AS m ON m.market_id    = i.market_id      -- every market has a region (NOT NULL)
JOIN dbo.dim_commodity AS c ON c.commodity_id = i.commodity_id   -- crop_id may be NULL
LEFT JOIN dbo.v_crop_calendar_monthly AS cal
       ON  cal.region_id    = m.region_id
       AND cal.crop_id      = c.crop_id     -- NULL crop_id never equals anything: unmatched, as intended
       AND cal.month_number = i.month_number;
GO