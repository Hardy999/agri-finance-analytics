-- 92_check_calendar_monthly.sql
-- Phase 5A, Step 2 checks for v_crop_calendar_monthly. Run AFTER 22.
-- Window lengths are recomputed here straight from dim_crop_calendar, by
-- arithmetic, not by counting dekads, so the check does not reuse the view's logic.

USE AgriFinance;

-- CHECK 1 - Size. Expect: 456 rows, 38 calendar rows, 0 rows that are not
-- exactly 12 months.
SELECT COUNT(*) AS view_rows,
       COUNT(DISTINCT CONCAT(region_id, '|', season_label)) AS calendar_rows,
       (SELECT COUNT(*) FROM (
            SELECT region_id, season_label FROM dbo.v_crop_calendar_monthly
            GROUP BY region_id, season_label HAVING COUNT(*) <> 12) AS x) AS not_12_months
FROM dbo.v_crop_calendar_monthly;

-- CHECK 2 - Every window's dekads all landed in some month, none twice.
-- Length by arithmetic: forward = end - start + 1; wrapped = (36 - start + 1) + end.
-- Expect: 0 rows, and the totals in CHECK 3.
WITH len AS (
    SELECT region_id, crop_name,
           CASE WHEN eos_s <= eos_e THEN eos_e - eos_s + 1
                ELSE 36 - eos_s + 1 + eos_e END AS harvest_len,
           CASE WHEN sos_s <= sos_e THEN sos_e - sos_s + 1
                ELSE 36 - sos_s + 1 + sos_e END AS sowing_len
    FROM dbo.dim_crop_calendar
), got AS (
    SELECT region_id, season_label,
           SUM(harvest_dekads) AS harvest_sum, SUM(sowing_dekads) AS sowing_sum
    FROM dbo.v_crop_calendar_monthly
    GROUP BY region_id, season_label
)
SELECT l.region_id, l.crop_name, l.harvest_len, g.harvest_sum, l.sowing_len, g.sowing_sum
FROM len AS l
LEFT JOIN got AS g ON g.region_id = l.region_id AND g.season_label = l.crop_name
WHERE g.harvest_sum IS NULL OR g.harvest_sum <> l.harvest_len OR g.sowing_sum <> l.sowing_len;

-- CHECK 3 - Totals. Expect: harvest 146, sowing 172 (window lengths summed
-- from the clean CSV, 23 and 26 Nov).
SELECT SUM(harvest_dekads) AS harvest_total, SUM(sowing_dekads) AS sowing_total
FROM dbo.v_crop_calendar_monthly;

-- CHECK 4 - Harvests that cross the new year land in BOTH December and
-- January. Expect: 7 and 7.
SELECT (SELECT COUNT(*) FROM dbo.dim_crop_calendar WHERE harvest_crosses_year = 1) AS crossing_rows,
       (SELECT COUNT(*) FROM dbo.dim_crop_calendar AS c
        WHERE c.harvest_crosses_year = 1
          AND EXISTS (SELECT 1 FROM dbo.v_crop_calendar_monthly v
                      WHERE v.region_id = c.region_id AND v.season_label = c.crop_name
                        AND v.month_number = 12 AND v.harvest_dekads > 0)
          AND EXISTS (SELECT 1 FROM dbo.v_crop_calendar_monthly v
                      WHERE v.region_id = c.region_id AND v.season_label = c.crop_name
                        AND v.month_number = 1  AND v.harvest_dekads > 0)) AS in_dec_and_jan;

-- CHECK 5 - Wa's row (Upper West millet). Expect: harvest Nov 3, nothing else;
-- sowing May 3, Jun 1, nothing else.
SELECT month_name, sowing_dekads, harvest_dekads
FROM dbo.v_crop_calendar_monthly
WHERE region_name = 'UPPER WEST' AND season_label = 'Millet'
  AND (sowing_dekads > 0 OR harvest_dekads > 0)
ORDER BY month_number;

-- CHECK 6 - The two retry examples. Expect Eastern: Dec 3, Jan 1.
-- Western: Dec 3, Jan 2.
SELECT region_name, month_name, harvest_dekads
FROM dbo.v_crop_calendar_monthly
WHERE region_name IN ('EASTERN', 'WESTERN') AND season_label = 'Maize (Second)'
  AND harvest_dekads > 0
ORDER BY region_name, month_number;