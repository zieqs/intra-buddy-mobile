-- Apply a programme to a student's enrollment, derive the placement window,
-- and top up server-owned weekly logbook rows. Also repair the student profile
-- RPC, teach the signup trigger about programme_id, and backfill existing
-- matched students in current enrollment semesters.
--
-- Applied to the shared project as migration 20261222114654.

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
    order by s.registration_open desc, s.is_active desc nulls last, s.start_date desc, s.id desc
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

create or replace function public.complete_academic_profile(p_programme_id integer)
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
    perform private.apply_programme_to_student(auth.uid(), p_programme_id, null);
  elsif v_user.institute = v_programme.institute
    and v_user.programme_code = v_programme.programme_code
    and v_user.programme_short_name = v_programme.programme_short_name
    and v_user.level_of_study = v_programme.level_of_study then
    perform private.apply_programme_to_student(auth.uid(), p_programme_id, null);
  else
    raise exception 'Your programme is already set. Contact your coordinator to change it.'
      using errcode = 'P0409';
  end if;
end;
$$;

revoke all on function public.complete_academic_profile(integer) from public;
revoke all on function public.complete_academic_profile(integer) from anon;
grant execute on function public.complete_academic_profile(integer) to authenticated;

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
    v_programme_id := (new.raw_user_meta_data->>'programme_id')::integer;
    select *
    into v_programme
    from public.academic_programmes p
    where p.id = v_programme_id
      and p.is_active;
    if found then
      v_has_programme := true;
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

do $$
declare
  r record;
begin
  for r in
    select ss.student_id, ss.semester_id, p.id as programme_id
    from public.student_semesters ss
    join public.semesters s on s.id = ss.semester_id
    join public.users u on u.id = ss.student_id and u.role = 'student'
    join public.academic_programmes p
      on p.institute = u.institute
     and p.programme_code = u.programme_code
     and p.programme_short_name = u.programme_short_name
     and p.level_of_study = u.level_of_study
     and p.is_active
    where s.is_active is true
       or s.registration_open is true
  loop
    perform private.apply_programme_to_student(r.student_id, r.programme_id, r.semester_id);
  end loop;
end $$;
