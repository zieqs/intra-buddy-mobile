-- Removes every row and storage object created for the fictional promo student
-- (promo.aisya@s.unikl.edu.my). Run only when the promo account is no longer
-- needed; do not run before the final video is approved.
--
-- Note: deleting storage.objects metadata rows removes the object records; the
-- underlying files are cleaned up by Supabase's storage maintenance. For an
-- immediate full purge, also delete the folder in the Storage dashboard.

begin;

delete from storage.objects
where bucket_id = 'student-documents'
  and name like (
    (select id::text from public.users where email = 'promo.aisya@s.unikl.edu.my') || '/%'
  );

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
