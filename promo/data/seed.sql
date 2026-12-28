-- Seed fictional promo student data for the INTRA Buddy promo video.
-- Target user: promo.aisya@s.unikl.edu.my (only this user's rows are touched).
-- Safe to re-run. Execute via Supabase MCP execute_sql or the SQL editor.
--
-- Preconditions:
--   1. Auth user exists (Auth REST signup, email confirmation off)
--      and complete_academic_profile(11) was called:
--        -> student_semesters row for semester 1, 18 weekly_logbook_tracking rows
--   2. Three PDFs uploaded to storage bucket `student-documents` at:
--        5846ea62-d80c-4c17-8f9e-fbcb9bbfcdbf/1798453185933.pdf  (offer letter)
--        5846ea62-d80c-4c17-8f9e-fbcb9bbfcdbf/1798453185934.pdf  (resume)
--        5846ea62-d80c-4c17-8f9e-fbcb9bbfcdbf/1798453185935.pdf  (insurance letter)

begin;

-- ---------------------------------------------------------------------------
-- Jobs (4)
-- ---------------------------------------------------------------------------
delete from public.job_applications j
using public.users u
where j.student_id = u.id
  and u.email = 'promo.aisya@s.unikl.edu.my';

insert into public.job_applications (student_id, company_name, position, application_date, status, notes)
select u.id, v.company_name, v.position, v.application_date::date, v.status::public.application_status, v.notes
from public.users u
cross join (values
  ('Petronas Digital', 'Software Engineering Intern', '2026-12-01', 'Interview', 'Technical interview on 2 Jan, 10am'),
  ('Shopee Malaysia', 'Mobile Developer Intern', '2026-12-10', 'Pending', 'Applied via careers portal'),
  ('Grab Malaysia', 'Frontend Engineering Intern', '2026-11-18', 'Offer', 'Offer letter received — review by 5 Jan'),
  ('Axiata', 'QA Engineering Intern', '2026-11-05', 'Rejected', 'Thank you for applying')
) as v(company_name, position, application_date, status, notes)
where u.email = 'promo.aisya@s.unikl.edu.my';

-- ---------------------------------------------------------------------------
-- Notifications (5: 3 unread, 2 read)
-- ---------------------------------------------------------------------------
delete from public.notifications n
using public.users u
where n.recipient_id = u.id
  and u.email = 'promo.aisya@s.unikl.edu.my';

insert into public.notifications (recipient_id, title, body, type, is_read, created_at)
select u.id, v.title, v.body, v.type, v.is_read, now() - v.age
from public.users u
cross join (values
  ('Logbook Reminder', 'Week 9 logbook is due this Sunday. Submit before the deadline.', 'logbook_reminder', false, interval '2 hours'),
  ('Placement Visit Schedule', 'Your coordinator will visit on 14 Jan 2027. Confirm your address in Profile.', 'broadcast', false, interval '5 hours'),
  ('INTRA Briefing — Week 9', 'Week 9 briefing will be held at BK5 this Thursday, 2pm.', 'broadcast', false, interval '1 day'),
  ('Document Verification', 'Your offer letter has been verified by the coordinator.', 'system', true, interval '3 days'),
  ('Welcome to INTRA Session 1 2026/2027', 'Your enrollment is now active. Start your checklist on the Journey tab.', 'system', true, interval '5 days')
) as v(title, body, type, is_read, age)
where u.email = 'promo.aisya@s.unikl.edu.my';

-- ---------------------------------------------------------------------------
-- Documents (3)
-- ---------------------------------------------------------------------------
delete from public.digital_wallet_items d
using public.users u
where d.student_id = u.id
  and u.email = 'promo.aisya@s.unikl.edu.my';

insert into public.digital_wallet_items (student_id, item_name, file_path, file_type, uploaded_at)
select u.id, v.item_name, u.id::text || v.suffix, 'pdf', now() - v.age
from public.users u
cross join (values
  ('INTRA Offer Letter.pdf', '/1798453185933.pdf', interval '2 days'),
  ('Resume 2026.pdf', '/1798453185934.pdf', interval '6 days'),
  ('Insurance Coverage Letter.pdf', '/1798453185935.pdf', interval '12 days')
) as v(item_name, suffix, age)
where u.email = 'promo.aisya@s.unikl.edu.my';

-- ---------------------------------------------------------------------------
-- Logbook: weeks ending before today are submitted; current + future are not.
-- (Today 2026-12-28: weeks 1-8 submitted, week 9 current/unsubmitted.)
-- ---------------------------------------------------------------------------
update public.weekly_logbook_tracking w
set is_submitted = true,
    submitted_at = (((w.week_end_date - 1) + time '18:00') at time zone 'Asia/Kuala_Lumpur')
from public.users u
where w.student_id = u.id
  and u.email = 'promo.aisya@s.unikl.edu.my'
  and w.semester_id = 1
  and w.week_end_date < (now() at time zone 'Asia/Kuala_Lumpur')::date;

update public.weekly_logbook_tracking w
set is_submitted = false, submitted_at = null
from public.users u
where w.student_id = u.id
  and u.email = 'promo.aisya@s.unikl.edu.my'
  and w.semester_id = 1
  and w.week_end_date >= (now() at time zone 'Asia/Kuala_Lumpur')::date;

-- ---------------------------------------------------------------------------
-- Checklist: all 10 semester-1 templates, with every past-due item completed
-- (6 rows: the 4 pre-internship items + mid-term report + supervisor visit).
-- ---------------------------------------------------------------------------
delete from public.student_checklists sc
using public.users u
where sc.student_id = u.id
  and u.email = 'promo.aisya@s.unikl.edu.my';

insert into public.student_checklists (student_id, checklist_item_id, is_completed, due_date)
select u.id, t.id, false, t.due_date
from public.users u
cross join public.checklist_templates t
where u.email = 'promo.aisya@s.unikl.edu.my'
  and t.semester_id = 1;

update public.student_checklists sc
set is_completed = true, completed_at = now() - interval '10 days'
from public.users u, public.checklist_templates t
where sc.student_id = u.id
  and u.email = 'promo.aisya@s.unikl.edu.my'
  and sc.checklist_item_id = t.id
  and t.semester_id = 1
  and t.due_date < (now() at time zone 'Asia/Kuala_Lumpur')::date;

commit;

-- ---------------------------------------------------------------------------
-- After capturing logbook-submitted.png (Submit tapped in the app), reset the
-- current week back to unsubmitted so the state stays clean (also a no-op on a
-- fresh seed):
-- ---------------------------------------------------------------------------
-- update public.weekly_logbook_tracking w
-- set is_submitted = false, submitted_at = null
-- from public.users u
-- where w.student_id = u.id
--   and u.email = 'promo.aisya@s.unikl.edu.my'
--   and w.semester_id = 1
--   and w.week_end_date >= (now() at time zone 'Asia/Kuala_Lumpur')::date;
