-- UAT content fixes for the FAQ knowledge base.
--
-- 1. The reminder FAQ listed "time" as a keyword, so "What's the time now?"
--    was answered with the logbook-reminder copy. Keywords should describe the
--    topic, not generic nouns. The matcher also ignores filler now, but the
--    data should not rely on that.
-- 2. "FYP 1 When is the presentation" is not an INTRA Buddy topic; keep the row
--    for history but stop publishing it.

update faqs
set keywords = array['reminder', 'notification', 'deadline']
where id = 16;

update faqs
set is_published = false
where id = 7;
