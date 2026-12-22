-- Executable SQL regression checks for the 2026-12-22 INTRA duration migrations.
-- Runs inside a transaction and rolls back all synthetic users/rows.
--
-- Run against a linked project (or in the SQL editor):
--   supabase db query --remote --file supabase/verification/20261222_intra_duration_modes.sql

begin;

-- 1. Catalogue, mapping, and function privileges.
do $$
declare
  v_active_count integer;
begin
  select count(*) into v_active_count
  from public.academic_programmes where is_active;
  if v_active_count <> 13 then
    raise exception 'expected 13 active programmes, got %', v_active_count;
  end if;

  if exists (
    select 1 from public.academic_programmes
    where is_active and not (
      (programme_short_name in ('BNS', 'BCE') and intra_duration_weeks = 24)
      or (programme_short_name in (
        'BSE', 'BCM', 'BCSS', 'BIMD', 'BCA', 'BIOT', 'BGD', 'DIT', 'DIM', 'DIA', 'DCNET'
      ) and intra_duration_weeks = 18)
    )
  ) then
    raise exception 'active programme duration mapping mismatch';
  end if;

  if exists (
    select 1 from public.academic_programmes
    where programme_short_name = 'BCT' and is_active
  ) then
    raise exception 'legacy BCT programme should be inactive';
  end if;

  if not has_function_privilege('anon', 'public.get_academic_options()', 'execute') then
    raise exception 'anon must be able to call get_academic_options';
  end if;
  if has_function_privilege('anon', 'public.complete_academic_profile(integer, integer)', 'execute') then
    raise exception 'anon must not be able to call complete_academic_profile';
  end if;
  if not has_function_privilege('authenticated', 'public.complete_academic_profile(integer, integer)', 'execute') then
    raise exception 'authenticated must be able to call complete_academic_profile';
  end if;
  if has_function_privilege('authenticated', 'private.apply_programme_to_student(uuid, integer, integer)', 'execute') then
    raise exception 'private helper must not be executable by authenticated';
  end if;
end $$;

-- 2. Signup trigger: valid 18/24 metadata, malformed metadata, and role hardening.
do $$
declare
  v_open_id integer;
  v_start date;
  v_bns_id integer;
  v_bse_id integer;
  v_bad_id uuid := 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1';
  v_24_id uuid := 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa2';
  v_18_id uuid := 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa3';
  v_spoof_id uuid := 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa4';
  v_duration integer;
  v_weeks integer;
  v_last_end date;
  v_role text;
  v_programme text;
begin
  select s.id, s.start_date into v_open_id, v_start
  from public.semesters s
  where s.registration_open
    and s.end_date >= (statement_timestamp() at time zone 'Asia/Kuala_Lumpur')::date
  order by s.start_date desc, s.id desc
  limit 1;
  if v_open_id is null then
    raise exception 'no open semester available for signup verification';
  end if;

  select id into v_bns_id from public.academic_programmes
  where programme_short_name = 'BNS' and is_active;
  select id into v_bse_id from public.academic_programmes
  where programme_short_name = 'BSE' and is_active;

  -- Invalid (overflowing) metadata must not abort account creation.
  insert into auth.users (id, email, raw_user_meta_data)
  values (
    v_bad_id, 'verify.overflow@example.com',
    jsonb_build_object(
      'full_name', 'Verify Overflow', 'role', 'student',
      'student_id', '90000000001', 'phone_number', '0123456789',
      'programme_id', '999999999999999999999999999999'
    )
  );
  select role, programme_short_name, duration_weeks
  into v_role, v_programme, v_duration
  from public.users u
  left join public.student_semesters ss on ss.student_id = u.id and ss.semester_id = v_open_id
  where u.id = v_bad_id;
  if v_role <> 'student' or v_programme is not null or v_duration is not null then
    raise exception 'malformed metadata should create an unconfigured student';
  end if;

  -- Valid 24-week programme seeds 24 server weeks.
  insert into auth.users (id, email, raw_user_meta_data)
  values (
    v_24_id, 'verify.24@example.com',
    jsonb_build_object(
      'full_name', 'Verify 24', 'role', 'student',
      'student_id', '90000000002', 'phone_number', '0123456789',
      'programme_id', v_bns_id::text
    )
  );
  select ss.duration_weeks,
         (select count(*) from public.weekly_logbook_tracking w
          where w.student_id = v_24_id and w.semester_id = v_open_id),
         (select max(w.week_end_date) from public.weekly_logbook_tracking w
          where w.student_id = v_24_id and w.semester_id = v_open_id)
  into v_duration, v_weeks, v_last_end
  from public.student_semesters ss
  where ss.student_id = v_24_id and ss.semester_id = v_open_id;
  if v_duration <> 24 or v_weeks <> 24 or v_last_end <> v_start + 168 then
    raise exception '24-week signup expected duration 24, 24 rows ending %, got duration %, rows %, end %',
      v_start + 168, v_duration, v_weeks, v_last_end;
  end if;

  -- Valid 18-week programme ignores spoofed role and seeds 18 server weeks.
  insert into auth.users (id, email, raw_user_meta_data)
  values (
    v_18_id, 'verify.18@example.com',
    jsonb_build_object(
      'full_name', 'Verify 18', 'role', 'coordinator',
      'student_id', '90000000003', 'phone_number', '0123456789',
      'programme_id', v_bse_id::text
    )
  );
  select u.role, u.programme_short_name, ss.duration_weeks,
         (select count(*) from public.weekly_logbook_tracking w
          where w.student_id = v_18_id and w.semester_id = v_open_id),
         (select max(w.week_end_date) from public.weekly_logbook_tracking w
          where w.student_id = v_18_id and w.semester_id = v_open_id)
  into v_role, v_programme, v_duration, v_weeks, v_last_end
  from public.users u
  join public.student_semesters ss on ss.student_id = u.id and ss.semester_id = v_open_id
  where u.id = v_18_id;
  if v_role <> 'student' or v_programme <> 'BSE' or v_duration <> 18 or v_weeks <> 18
     or v_last_end <> v_start + 126 then
    raise exception '18-week signup mismatch: role %, programme %, duration %, rows %, end %',
      v_role, v_programme, v_duration, v_weeks, v_last_end;
  end if;

  -- Extra valid account used by later checks.
  insert into auth.users (id, email, raw_user_meta_data)
  values (
    v_spoof_id, 'verify.spoof@example.com',
    jsonb_build_object(
      'full_name', 'Verify Spoof', 'role', 'coordinator',
      'student_id', '90000000004', 'phone_number', '0123456789',
      'programme_id', v_bse_id::text
    )
  );
end $$;

-- 3. Helper top-up, shortening, and submitted-week protection.
do $$
declare
  v_open_id integer;
  v_start date;
  v_bns_id integer;
  v_bse_id integer;
  v_uid uuid := 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa3';
  v_duration integer;
  v_weeks integer;
  v_last_end date;
  v_week5_submitted boolean;
  v_week5_at timestamptz;
begin
  select s.id, s.start_date into v_open_id, v_start
  from public.semesters s
  where s.registration_open
    and s.end_date >= (statement_timestamp() at time zone 'Asia/Kuala_Lumpur')::date
  order by s.start_date desc, s.id desc limit 1;
  select id into v_bns_id from public.academic_programmes where programme_short_name = 'BNS' and is_active;
  select id into v_bse_id from public.academic_programmes where programme_short_name = 'BSE' and is_active;

  update public.weekly_logbook_tracking
  set is_submitted = true, submitted_at = '2027-01-01 00:00:00+00'
  where student_id = v_uid and semester_id = v_open_id and week_number = 5;

  perform private.apply_programme_to_student(v_uid, v_bns_id, v_open_id);
  select ss.duration_weeks,
         (select count(*) from public.weekly_logbook_tracking w
          where w.student_id = v_uid and w.semester_id = v_open_id),
         (select max(w.week_end_date) from public.weekly_logbook_tracking w
          where w.student_id = v_uid and w.semester_id = v_open_id),
         (select bool_or(w.is_submitted) from public.weekly_logbook_tracking w
          where w.student_id = v_uid and w.semester_id = v_open_id and w.week_number = 5),
         (select max(w.submitted_at) from public.weekly_logbook_tracking w
          where w.student_id = v_uid and w.semester_id = v_open_id and w.week_number = 5)
  into v_duration, v_weeks, v_last_end, v_week5_submitted, v_week5_at
  from public.student_semesters ss
  where ss.student_id = v_uid and ss.semester_id = v_open_id;
  if v_duration <> 24 or v_weeks <> 24 or v_last_end <> v_start + 168
     or not v_week5_submitted or v_week5_at <> '2027-01-01 00:00:00+00'::timestamptz then
    raise exception '24-week top-up mismatch (duration %, rows %, end %, submitted %, at %)',
      v_duration, v_weeks, v_last_end, v_week5_submitted, v_week5_at;
  end if;

  perform private.apply_programme_to_student(v_uid, v_bse_id, v_open_id);
  select ss.duration_weeks,
         (select count(*) from public.weekly_logbook_tracking w
          where w.student_id = v_uid and w.semester_id = v_open_id),
         (select bool_or(w.is_submitted) from public.weekly_logbook_tracking w
          where w.student_id = v_uid and w.semester_id = v_open_id and w.week_number = 5)
  into v_duration, v_weeks, v_week5_submitted
  from public.student_semesters ss
  where ss.student_id = v_uid and ss.semester_id = v_open_id;
  if v_duration <> 18 or v_weeks <> 18 or not v_week5_submitted then
    raise exception '18-week shortening should remove only unsubmitted extras';
  end if;

  perform private.apply_programme_to_student(v_uid, v_bns_id, v_open_id);
  update public.weekly_logbook_tracking
  set is_submitted = true
  where student_id = v_uid and semester_id = v_open_id and week_number = 20;
  begin
    perform private.apply_programme_to_student(v_uid, v_bse_id, v_open_id);
    raise exception 'expected shortening rejection did not happen';
  exception when sqlstate 'P0409' then
    null;
  end;
  select ss.duration_weeks,
         (select count(*) from public.weekly_logbook_tracking w
          where w.student_id = v_uid and w.semester_id = v_open_id),
         (select bool_or(w.is_submitted) from public.weekly_logbook_tracking w
          where w.student_id = v_uid and w.semester_id = v_open_id and w.week_number = 20)
  into v_duration, v_weeks, v_week5_submitted
  from public.student_semesters ss
  where ss.student_id = v_uid and ss.semester_id = v_open_id;
  if v_duration <> 24 or v_weeks <> 24 or not v_week5_submitted then
    raise exception 'rejected shortening must leave rows/duration untouched';
  end if;
end $$;

-- 4. complete_academic_profile: first setup, same-programme repair, different-programme rejection.
do $$
declare
  v_open_id integer;
  v_bse_id integer;
  v_bns_id integer;
  v_uid uuid := 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1';
  v_duration integer;
  v_weeks integer;
  v_programme text;
begin
  select s.id into v_open_id
  from public.semesters s
  where s.registration_open
    and s.end_date >= (statement_timestamp() at time zone 'Asia/Kuala_Lumpur')::date
  order by s.start_date desc, s.id desc limit 1;
  select id into v_bse_id from public.academic_programmes where programme_short_name = 'BSE' and is_active;
  select id into v_bns_id from public.academic_programmes where programme_short_name = 'BNS' and is_active;

  perform set_config('request.jwt.claims',
    jsonb_build_object('sub', v_uid::text, 'role', 'authenticated')::text, true);

  perform public.complete_academic_profile(v_bse_id, v_open_id);
  select u.programme_short_name, ss.duration_weeks,
         (select count(*) from public.weekly_logbook_tracking w
          where w.student_id = v_uid and w.semester_id = v_open_id)
  into v_programme, v_duration, v_weeks
  from public.users u
  join public.student_semesters ss on ss.student_id = u.id and ss.semester_id = v_open_id
  where u.id = v_uid;
  if v_programme <> 'BSE' or v_duration <> 18 or v_weeks <> 18 then
    raise exception 'first profile completion failed (%, %, %)', v_programme, v_duration, v_weeks;
  end if;

  -- Simulate a legacy same-programme account missing duration/weeks.
  update public.student_semesters
  set duration_weeks = null, placement_start_date = null, placement_end_date = null
  where student_id = v_uid and semester_id = v_open_id;
  delete from public.weekly_logbook_tracking
  where student_id = v_uid and semester_id = v_open_id;
  perform public.complete_academic_profile(v_bse_id, v_open_id);
  select ss.duration_weeks,
         (select count(*) from public.weekly_logbook_tracking w
          where w.student_id = v_uid and w.semester_id = v_open_id)
  into v_duration, v_weeks
  from public.student_semesters ss
  where ss.student_id = v_uid and ss.semester_id = v_open_id;
  if v_duration <> 18 or v_weeks <> 18 then
    raise exception 'same-programme repair failed (duration %, rows %)', v_duration, v_weeks;
  end if;

  begin
    perform public.complete_academic_profile(v_bns_id, v_open_id);
    raise exception 'expected different-programme rejection did not happen';
  exception when sqlstate 'P0409' then
    null;
  end;

  -- Legacy/unmatched academic values (e.g. Demo Institute) must allow the
  -- student to replace them with an active catalogue programme.
  update public.users
  set institute = 'Demo Institute', programme_code = 'DEMO-IT',
      programme_short_name = 'Demo IT', level_of_study = 'Diploma'
  where id = v_uid;
  update public.student_semesters
  set duration_weeks = null, placement_start_date = null, placement_end_date = null
  where student_id = v_uid and semester_id = v_open_id;
  delete from public.weekly_logbook_tracking
  where student_id = v_uid and semester_id = v_open_id;
  perform public.complete_academic_profile(v_bse_id, v_open_id);
  select u.programme_short_name, ss.duration_weeks,
         (select count(*) from public.weekly_logbook_tracking w
          where w.student_id = v_uid and w.semester_id = v_open_id)
  into v_programme, v_duration, v_weeks
  from public.users u
  join public.student_semesters ss on ss.student_id = u.id and ss.semester_id = v_open_id
  where u.id = v_uid;
  if v_programme <> 'BSE' or v_duration <> 18 or v_weeks <> 18 then
    raise exception 'legacy unmatched programme replacement failed (%, %, %)',
      v_programme, v_duration, v_weeks;
  end if;
end $$;

-- 5. Multi-enrollment: explicit p_semester_id targets the requested enrollment.
do $$
declare
  v_open_id integer;
  v_active_id integer;
  v_bse_id integer;
  v_uid uuid := 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa4';
  v_duration integer;
  v_weeks integer;
begin
  select s.id into v_open_id
  from public.semesters s
  where s.registration_open
    and s.end_date >= (statement_timestamp() at time zone 'Asia/Kuala_Lumpur')::date
  order by s.start_date desc, s.id desc limit 1;
  select id into v_active_id from public.semesters where is_active is true limit 1;
  select id into v_bse_id from public.academic_programmes where programme_short_name = 'BSE' and is_active;

  if v_active_id is null or v_active_id = v_open_id then
    raise exception 'verification needs distinct active and open semesters';
  end if;

  -- The add-enrollment guard only allows registration-open semesters; disable
  -- it briefly inside this rolled-back test transaction to seed a second row.
  alter table public.student_semesters disable trigger guard_semester_enrollment;
  insert into public.student_semesters (student_id, semester_id)
  values (v_uid, v_active_id)
  on conflict (student_id, semester_id) do nothing;
  alter table public.student_semesters enable trigger guard_semester_enrollment;

  perform set_config('request.jwt.claims',
    jsonb_build_object('sub', v_uid::text, 'role', 'authenticated')::text, true);

  -- Target open semester: active enrollment must remain untouched.
  perform public.complete_academic_profile(v_bse_id, v_open_id);
  select ss.duration_weeks,
         (select count(*) from public.weekly_logbook_tracking w
          where w.student_id = v_uid and w.semester_id = v_active_id)
  into v_duration, v_weeks
  from public.student_semesters ss
  where ss.student_id = v_uid and ss.semester_id = v_active_id;
  if v_duration is not null or v_weeks <> 0 then
    raise exception 'explicit open-semester completion modified the active enrollment';
  end if;

  -- Target active semester explicitly.
  perform public.complete_academic_profile(v_bse_id, v_active_id);
  select ss.duration_weeks,
         (select count(*) from public.weekly_logbook_tracking w
          where w.student_id = v_uid and w.semester_id = v_active_id)
  into v_duration, v_weeks
  from public.student_semesters ss
  where ss.student_id = v_uid and ss.semester_id = v_active_id;
  if v_duration <> 18 or v_weeks <> 18 then
    raise exception 'explicit active-semester completion failed (duration %, rows %)', v_duration, v_weeks;
  end if;
end $$;

-- 6. Coordinator programme correction audit + unrelated application Offer branch.
do $$
declare
  v_open_id integer;
  v_actor_id uuid;
  v_bns_id integer;
  v_uid uuid := 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1';
  v_app_id integer;
  v_duration integer;
  v_programme text;
  v_weeks integer;
  v_audit_count integer;
  v_offer_status text;
begin
  select s.id into v_open_id
  from public.semesters s
  where s.registration_open
    and s.end_date >= (statement_timestamp() at time zone 'Asia/Kuala_Lumpur')::date
  order by s.start_date desc, s.id desc limit 1;
  select id into v_actor_id from public.users where role = 'coordinator' order by id limit 1;
  select id into v_bns_id from public.academic_programmes where programme_short_name = 'BNS' and is_active;

  perform public.manage_student_record(
    v_actor_id, true, v_uid, v_open_id, 'programme',
    jsonb_build_object('reason', 'Verification programme correction', 'programme_id', v_bns_id),
    null
  );

  select u.programme_short_name, ss.duration_weeks,
         (select count(*) from public.weekly_logbook_tracking w
          where w.student_id = v_uid and w.semester_id = v_open_id),
         (select count(*) from public.student_management_audit a
          where a.student_id = v_uid and a.semester_id = v_open_id and a.action = 'programme'
            and a.before_value ? 'duration_weeks' and a.after_value ? 'duration_weeks')
  into v_programme, v_duration, v_weeks, v_audit_count
  from public.users u
  join public.student_semesters ss on ss.student_id = u.id and ss.semester_id = v_open_id
  where u.id = v_uid;
  if v_programme <> 'BNS' or v_duration <> 24 or v_weeks <> 24 or v_audit_count <> 1 then
    raise exception 'coordinator programme correction failed (%, %, %, audit %)',
      v_programme, v_duration, v_weeks, v_audit_count;
  end if;

  begin
    perform public.manage_student_record(
      v_actor_id, true, v_uid, v_open_id, 'programme',
      jsonb_build_object('reason', 'Bad id', 'programme_id', '999999999999999999999999'),
      null
    );
    raise exception 'expected invalid programme id rejection did not happen';
  exception when sqlstate '22023' then
    null;
  end;

  insert into public.job_applications (student_id, semester_id, company_name, status)
  values (v_uid, v_open_id, 'Verification Co', 'Pending')
  returning id into v_app_id;

  perform public.manage_student_record(
    v_actor_id, true, v_uid, v_open_id, 'application',
    jsonb_build_object('reason', 'Offer verification', 'status', 'Offer'),
    v_app_id
  );
  select status::text into v_offer_status
  from public.job_applications where id = v_app_id;
  if v_offer_status <> 'Offer' then
    raise exception 'Offer application status should be accepted, got %', v_offer_status;
  end if;
end $$;

-- 7. Dashboard duration counts match a manual count for the active semester.
do $$
declare
  v_actor_id uuid;
  v_actual jsonb;
  v_expected jsonb;
begin
  select id into v_actor_id from public.users where role = 'coordinator' order by id limit 1;
  perform set_config('request.jwt.claims',
    jsonb_build_object('sub', v_actor_id::text, 'role', 'authenticated')::text, true);

  select (public.get_coordinator_dashboard())->'durationCounts' into v_actual;
  select jsonb_build_object(
    '18', count(*) filter (where ss.duration_weeks = 18),
    '24', count(*) filter (where ss.duration_weeks = 24),
    'unset', count(*) filter (where ss.duration_weeks is null or ss.duration_weeks not in (18, 24))
  ) into v_expected
  from public.student_semesters ss
  join public.semesters s on s.id = ss.semester_id and s.is_active is true
  join public.users u on u.id = ss.student_id and u.role = 'student';

  if v_actual is distinct from v_expected then
    raise exception 'dashboard durationCounts mismatch: actual %, expected %', v_actual, v_expected;
  end if;
end $$;

select 'ALL SQL VERIFICATION CHECKS PASSED' as result;

rollback;
