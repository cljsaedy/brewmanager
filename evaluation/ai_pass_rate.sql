-- chapter 4 ai summary pass rate (evaluation part 3)
-- how to use: in owner settings make a Back up, copy the .db file to the pc,
-- open it in DB Browser for SQLite, Execute SQL tab, paste this, run it (ctrl+enter)
-- it only reads, it never changes the db
--
-- the app saves 1 ai_outcome on every submitted day (it tries the ai once, at submit):
--   ai            the ai text passed every check and is the email's summary
--   check_failed  the ai answered but failed the app's checks (json shape, a number not in
--                 the facts, the word "tally", or markdown), the template was used
--   no_key        no groq key saved, the ai wasnt tried
--   call_failed   the ai couldnt be reached (no internet, timeout, wrong key, groq error)
--   already_sent  the ai text passed, but the email was already sent so it wasnt used
--
-- pass rate = ai / (ai + check_failed)
-- only days the ai actually answered count, so it measures the ai, not the internet or setup
-- no_key, call_failed and already_sent are counted on their own, not in the pass rate
-- days with no outcome (closed days, days from before this column existed) are left out

-- 1) the pass rate
SELECT
  SUM(ai_outcome = 'ai')                       AS passed,
  SUM(ai_outcome = 'check_failed')             AS failed_checks,
  SUM(ai_outcome IN ('ai', 'check_failed'))    AS ai_answered,
  ROUND(
    100.0 * SUM(ai_outcome = 'ai')
    / NULLIF(SUM(ai_outcome IN ('ai', 'check_failed')), 0),
    2
  )                                            AS pass_rate_percent,
  SUM(ai_outcome = 'no_key')                   AS no_key,
  SUM(ai_outcome = 'call_failed')              AS call_failed,
  SUM(ai_outcome = 'already_sent')             AS already_sent,
  MIN(business_date)                           AS first_day,
  MAX(business_date)                           AS last_day
FROM business_days
WHERE status = 'submitted' AND ai_outcome IS NOT NULL;

-- 2) every day on its own, for the appendix table
-- (DB Browser shows the result of the last query it runs, select this part and run it alone to see it)
SELECT
  business_date,
  ai_outcome,
  summary_source
FROM business_days
WHERE status = 'submitted' AND ai_outcome IS NOT NULL
ORDER BY business_date;
