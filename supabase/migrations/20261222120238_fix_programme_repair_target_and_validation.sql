-- Fixes from the final review:
-- - complete_academic_profile accepts an explicit p_semester_id so the mobile
--   gate repairs the enrollment it is displaying (ownership still enforced by
--   the helper); fallback selection matches mobile pickCurrentEnrollment.
-- - signup metadata and coordinator programme ids parse safely for integers.
-- - coordinator application status allowlist matches the application_status
--   enum (includes Offer, not invalid Offer Declined).
--
-- Applied to the shared project as migration 20261222120238.

create or replace function private.apply_programme_to_student(
  p_student_id uuid,
  p_programme_id integer,
  p_semester_id integer default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_programme public.academic_programmes%rowtype;
  v_semester_id integer;
  v_semester_start date;
  v_old_duration integer;
  v_today date := (statement_timestamp() at time zone 'Asia/Kuala_Lumpur')::date;
begin
  select *
  into v_programme
  from public.academic_programmes p
  where p.id = p_programme_id
    and p.is_active;

  if not found then
    raise exception 'Unknown or inactive programme' using errcode = 'P0409';
  end if;

  perform 1
  from public.users u
  where u.id = p_student_id
    and u.role = 'student'
  for update;

  if not found then
    raise exception 'Student not found' using errcode = 'P0002';
  end if;

  update public.users
  set institute = v_programme.institute,
      programme_code = v_programme.programme_code,
      programme_short_name = v_programme.programme_short_name,
      level_of_study = v_programme.level_of_study,
      updated_at = now()
  where id = p_student_id;

  if p_semester_id is not null then
    select ss.semester_id, s.start_date, ss.duration_weeks
    into v_semester_id, v_semester_start, v_old_duration
    from public.student_semesters ss
    join public.semesters s on s.id = ss.semester_id
    where ss.student_id = p_student_id
      and ss.semester_id = p_semester_id
    for update of ss;

    if not found then
      raise exception 'Enrollment not found for this semester' using errcode = 'P0002';
    end if;
  else
    select ss.semester_id, s.start_date, ss.duration_weeks
    into v_semester_id, v_semester_start, v_old_duration
    from public.student_semesters ss
    join public.semesters s on s.id = ss.semester_id
    where ss.student_id = p_student_id
    order by
      (s.start_date <= v_today and s.end_date >= v_today) desc,
      s.is_active desc nulls last,
      s.start_date desc,
      s.id desc
    limit 1
    for update of ss;

    if not found then
      return;
    end if;
  end if;

  if exists (
    select 1
    from public.weekly_logbook_tracking w
    where w.student_id = p_student_id
      and w.semester_id = v_semester_id
      and w.week_number > v_programme.intra_duration_weeks
      and w.is_submitted = true
  ) then
    raise exception 'Submitted logbook weeks fall outside the new duration' using errcode = 'P0409';
  end if;

  delete from public.weekly_logbook_tracking w
  where w.student_id = p_student_id
    and w.semester_id = v_semester_id
    and w.week_number > v_programme.intra_duration_weeks
    and w.is_submitted is not true;

  update public.student_semesters
  set duration_weeks = v_programme.intra_duration_weeks,
      placement_start_date = v_semester_start,
      placement_end_date = v_semester_start + (7 * v_programme.intra_duration_weeks)
  where student_id = p_student_id
    and semester_id = v_semester_id;

  insert into public.weekly_logbook_tracking
    (student_id, semester_id, week_number, week_end_date, is_submitted)
  select
    p_student_id,
    v_semester_id,
    week_number,
    v_semester_start + (7 * week_number),
    false
  from generate_series(1, v_programme.intra_duration_weeks) as week_number
  on conflict (student_id, semester_id, week_number) do nothing;
end;
$$;

revoke all on function private.apply_programme_to_student(uuid, integer, integer) from public;

drop function if exists public.complete_academic_profile(integer);
create function public.complete_academic_profile(
  p_programme_id integer,
  p_semester_id integer default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_programme public.academic_programmes%rowtype;
  v_user public.users%rowtype;
begin
  if auth.uid() is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  select *
  into v_user
  from public.users u
  where u.id = auth.uid()
    and u.role = 'student'
  for update;

  if not found then
    raise exception 'Student access required' using errcode = '42501';
  end if;

  select *
  into v_programme
  from public.academic_programmes p
  where p.id = p_programme_id
    and p.is_active;

  if not found then
    raise exception 'Unknown or inactive programme' using errcode = 'P0409';
  end if;

  if v_user.institute is null
    and v_user.programme_code is null
    and v_user.programme_short_name is null
    and v_user.level_of_study is null then
    perform private.apply_programme_to_student(auth.uid(), p_programme_id, p_semester_id);
  elsif v_user.institute = v_programme.institute
    and v_user.programme_code = v_programme.programme_code
    and v_user.programme_short_name = v_programme.programme_short_name
    and v_user.level_of_study = v_programme.level_of_study then
    perform private.apply_programme_to_student(auth.uid(), p_programme_id, p_semester_id);
  else
    raise exception 'Your programme is already set. Contact your coordinator to change it.'
      using errcode = 'P0409';
  end if;
end;
$$;

revoke all on function public.complete_academic_profile(integer, integer) from public;
revoke all on function public.complete_academic_profile(integer, integer) from anon;
grant execute on function public.complete_academic_profile(integer, integer) to authenticated;

create or replace function private.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_programme public.academic_programmes%rowtype;
  v_programme_id integer;
  v_has_programme boolean := false;
  v_semester_id integer;
begin
  if new.raw_user_meta_data is not null
    and new.raw_user_meta_data ? 'programme_id'
    and new.raw_user_meta_data->>'programme_id' ~ '^[0-9]+$' then
    begin
      v_programme_id := (new.raw_user_meta_data->>'programme_id')::integer;
    exception
      when numeric_value_out_of_range or invalid_text_representation then
        v_programme_id := null;
    end;
    if v_programme_id is not null then
      select *
      into v_programme
      from public.academic_programmes p
      where p.id = v_programme_id
        and p.is_active;
      if found then
        v_has_programme := true;
      end if;
    end if;
  end if;

  insert into public.users
    (id, email, full_name, role, student_id, phone_number,
     institute, programme_code, programme_short_name, level_of_study)
  values (
    new.id,
    new.email,
    coalesce(new.raw_user_meta_data->>'full_name', ''),
    'student',
    new.raw_user_meta_data->>'student_id',
    new.raw_user_meta_data->>'phone_number',
    case when v_has_programme then v_programme.institute end,
    case when v_has_programme then v_programme.programme_code end,
    case when v_has_programme then v_programme.programme_short_name end,
    case when v_has_programme then v_programme.level_of_study end
  )
  on conflict (id) do update
  set email = excluded.email,
      full_name = excluded.full_name,
      student_id = excluded.student_id,
      phone_number = excluded.phone_number,
      institute = coalesce(excluded.institute, public.users.institute),
      programme_code = coalesce(excluded.programme_code, public.users.programme_code),
      programme_short_name = coalesce(excluded.programme_short_name, public.users.programme_short_name),
      level_of_study = coalesce(excluded.level_of_study, public.users.level_of_study),
      updated_at = now();

  select s.id
  into v_semester_id
  from public.semesters s
  where s.registration_open
    and s.end_date >= (statement_timestamp() at time zone 'Asia/Kuala_Lumpur')::date
  order by s.start_date desc, s.id desc
  limit 1
  for share;

  if v_semester_id is not null then
    insert into public.student_semesters (student_id, semester_id)
    values (new.id, v_semester_id)
    on conflict (student_id, semester_id) do nothing;
  end if;

  if v_has_programme then
    perform private.apply_programme_to_student(new.id, v_programme_id, v_semester_id);
  end if;

  return new;
end;
$$;

create or replace function public.manage_student_record(
  p_actor_id uuid,
  p_super boolean,
  p_student_id uuid,
  p_semester_id integer,
  p_action text,
  p_payload jsonb,
  p_entry_id integer default null
)
returns jsonb
language plpgsql
set search_path to ''
as $$
declare
  v_before jsonb;
  v_after jsonb;
  v_reason text := btrim(p_payload->>'reason');
  v_target text := p_student_id::text;
  v_record_semester integer;
  v_programme_id integer;
begin
  if not p_super or not exists (select 1 from public.users where id = p_actor_id and role = 'coordinator') then
    raise exception 'Super coordinator access required' using errcode = '42501';
  end if;
  if v_reason is null or length(v_reason) not between 1 and 2000 then
    raise exception 'A reason of 1–2000 characters is required' using errcode = '22023';
  end if;
  perform 1 from public.users where id = p_student_id and role = 'student' for update;
  if not found then raise exception 'Student not found' using errcode = 'P0002'; end if;
  perform 1 from public.semesters where id = p_semester_id;
  if not found then raise exception 'Semester not found' using errcode = 'P0002'; end if;

  if p_action = 'profile' then
    if exists (select 1 from jsonb_object_keys(p_payload) k where k not in ('reason','phone_number','full_name','student_id','email')) then
      raise exception 'Restricted profile field' using errcode = '42501';
    end if;
    if p_payload ? 'full_name' and (length(btrim(p_payload->>'full_name')) not between 1 and 200 or p_payload->>'full_name' is null) then
      raise exception 'Valid full name required' using errcode = '22023';
    end if;
    select jsonb_build_object('full_name',full_name,'student_id',student_id,'email',email,'phone_number',phone_number) into v_before from public.users where id = p_student_id;
    update public.users set
      full_name = case when p_payload ? 'full_name' then btrim(p_payload->>'full_name') else full_name end,
      student_id = case when p_payload ? 'student_id' then nullif(btrim(p_payload->>'student_id'),'') else student_id end,
      email = case when p_payload ? 'email' then nullif(btrim(p_payload->>'email'),'') else email end,
      phone_number = case when p_payload ? 'phone_number' then nullif(btrim(p_payload->>'phone_number'),'') else phone_number end,
      updated_at = now() where id = p_student_id;
    select jsonb_build_object('full_name',full_name,'student_id',student_id,'email',email,'phone_number',phone_number) into v_after from public.users where id = p_student_id;
  elsif p_action = 'programme' then
    if exists (select 1 from jsonb_object_keys(p_payload) k where k not in ('reason','programme_id')) then
      raise exception 'Restricted programme field' using errcode = '42501';
    end if;
    if p_payload->>'programme_id' is null or p_payload->>'programme_id' !~ '^[0-9]+$' then
      raise exception 'Valid programme id required' using errcode = '22023';
    end if;
    begin
      v_programme_id := (p_payload->>'programme_id')::integer;
    exception
      when numeric_value_out_of_range or invalid_text_representation then
        raise exception 'Valid programme id required' using errcode = '22023';
    end;
    select jsonb_build_object(
      'institute', u.institute,
      'programme_code', u.programme_code,
      'programme_short_name', u.programme_short_name,
      'level_of_study', u.level_of_study,
      'duration_weeks', ss.duration_weeks
    ) into v_before
    from public.users u
    left join public.student_semesters ss
      on ss.student_id = u.id and ss.semester_id = p_semester_id
    where u.id = p_student_id;
    perform private.apply_programme_to_student(
      p_student_id,
      v_programme_id,
      p_semester_id
    );
    select jsonb_build_object(
      'institute', u.institute,
      'programme_code', u.programme_code,
      'programme_short_name', u.programme_short_name,
      'level_of_study', u.level_of_study,
      'duration_weeks', ss.duration_weeks
    ) into v_after
    from public.users u
    left join public.student_semesters ss
      on ss.student_id = u.id and ss.semester_id = p_semester_id
    where u.id = p_student_id;
  elsif p_action = 'application' then
    select to_jsonb(a), a.semester_id into v_before, v_record_semester from public.job_applications a where id = p_entry_id and student_id = p_student_id for update;
    if not found then raise exception 'Application not found' using errcode = 'P0002'; end if;
    if v_record_semester is not null and v_record_semester <> p_semester_id then
      raise exception 'Application is outside this semester' using errcode = '42501';
    end if;
    if p_payload->>'status' is null or p_payload->>'status' not in ('Pending','Interview','Offer','Rejected','Accepted') then
      raise exception 'Invalid application status' using errcode = '22023';
    end if;
    update public.job_applications set status = (p_payload->>'status')::public.application_status,
      override_reason = v_reason, updated_by_admin = p_actor_id, updated_at = now()
      where id = p_entry_id returning to_jsonb(job_applications.*) into v_after;
    v_target := p_entry_id::text;
  elsif p_action = 'checklist' then
    select to_jsonb(c), t.semester_id into v_before, v_record_semester from public.student_checklists c
      join public.checklist_templates t on t.id = c.checklist_item_id where c.id = p_entry_id and c.student_id = p_student_id for update of c;
    if not found then raise exception 'Checklist entry not found' using errcode = 'P0002'; end if;
    if v_record_semester is distinct from p_semester_id then raise exception 'Checklist is outside this semester' using errcode = '42501'; end if;
    if jsonb_typeof(p_payload->'is_completed') is distinct from 'boolean' then raise exception 'Completion state required' using errcode = '22023'; end if;
    update public.student_checklists set is_completed = (p_payload->>'is_completed')::boolean,
      completed_at = case when (p_payload->>'is_completed')::boolean then now() else null end,
      override_reason = v_reason, updated_by_admin = p_actor_id
      where id = p_entry_id returning to_jsonb(student_checklists.*) into v_after;
    v_target := p_entry_id::text;
  elsif p_action = 'review' then
    perform 1 from public.weekly_logbook_tracking where id = p_entry_id and student_id = p_student_id and semester_id = p_semester_id and is_submitted = true for update;
    if not found then raise exception 'Submitted logbook not found in this semester' using errcode = 'P0002'; end if;
    if p_payload->>'status' is null or p_payload->>'status' not in ('reviewed','corrections_requested') then raise exception 'Invalid review status' using errcode = '22023'; end if;
    select to_jsonb(r) into v_before from public.logbook_reviews r where logbook_id = p_entry_id;
    insert into public.logbook_reviews(logbook_id,status,feedback,reviewer_id)
      values (p_entry_id,p_payload->>'status',v_reason,p_actor_id)
      on conflict (logbook_id) do update set status = excluded.status, feedback = excluded.feedback, reviewer_id = excluded.reviewer_id, reviewed_at = now()
      returning to_jsonb(logbook_reviews.*) into v_after;
    v_target := p_entry_id::text;
  else
    raise exception 'Unknown management action' using errcode = '22023';
  end if;
  insert into public.student_management_audit(actor_id,student_id,semester_id,action,target_id,before_value,after_value,reason)
    values(p_actor_id,p_student_id,p_semester_id,p_action,v_target,v_before,v_after,v_reason);
  return jsonb_build_object('success',true);
end;
$$;
