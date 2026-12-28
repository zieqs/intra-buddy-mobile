-- Removes every database row created for the fictional promo student
-- (promo.aisya@s.unikl.edu.my). Run only when the promo account is no longer
-- needed; do not run before the final video is approved.
--
-- Notes:
-- * Storage files: Supabase blocks direct DELETEs on storage.objects
--   ("Direct deletion from storage tables is not allowed. Use the Storage API
--   instead."). Before running this script, remove the promo student's folder
--   (3 PDFs) via the Storage dashboard or the Storage API:
--     bucket: student-documents
--     folder: <promo user id>/   (get it from public.users by the email above)
-- * public.student_management_audit is append-only (DB trigger
--   reject_student_audit_change) and cannot be deleted from; any audit rows
--   mentioning this account are retained by design. The promo account has
--   never been managed through the coordinator dashboard, so none exist.

begin;

-- Logbook reviews referencing the promo student's logbook weeks
delete from public.logbook_reviews lr
using public.weekly_logbook_tracking w, public.users u
where lr.logbook_id = w.id
  and w.student_id = u.id
  and u.email = 'promo.aisya@s.unikl.edu.my';

-- Coordinator assignments for the promo student
delete from public.coordinator_student_assignments csa
using public.users u
where csa.student_id = u.id
  and u.email = 'promo.aisya@s.unikl.edu.my';

delete from public.notifications
where recipient_id in (select id from public.users where email = 'promo.aisya@s.unikl.edu.my');

delete from public.job_applications
where student_id in (select id from public.users where email = 'promo.aisya@s.unikl.edu.my');

delete from public.digital_wallet_items
where student_id in (select id from public.users where email = 'promo.aisya@s.unikl.edu.my');

delete from public.chat_messages
where session_id in (
  select id from public.chat_sessions
  where student_id in (select id from public.users where email = 'promo.aisya@s.unikl.edu.my')
);

delete from public.chat_sessions
where student_id in (select id from public.users where email = 'promo.aisya@s.unikl.edu.my');

delete from public.weekly_logbook_tracking
where student_id in (select id from public.users where email = 'promo.aisya@s.unikl.edu.my');

delete from public.student_checklists
where student_id in (select id from public.users where email = 'promo.aisya@s.unikl.edu.my');

delete from public.student_semesters
where student_id in (select id from public.users where email = 'promo.aisya@s.unikl.edu.my');

delete from public.users
where email = 'promo.aisya@s.unikl.edu.my';

delete from auth.users
where email = 'promo.aisya@s.unikl.edu.my';

commit;
