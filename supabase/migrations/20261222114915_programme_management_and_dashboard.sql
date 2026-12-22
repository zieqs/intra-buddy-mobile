-- Add an audited coordinator programme correction action and expose duration
-- counts on the coordinator dashboard.
--
-- Applied to the shared project as migration 20261222114915.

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
      (p_payload->>'programme_id')::integer,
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
    if p_payload->>'status' is null or p_payload->>'status' not in ('Pending','Interview','Accepted','Rejected','Offer Declined') then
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

create or replace function public.get_coordinator_dashboard()
returns jsonb
language plpgsql
stable
set search_path to ''
as $$
declare
  result jsonb;
  today date := (statement_timestamp() at time zone 'UTC')::date;
begin
  if not exists (
    select 1 from public.users where id = (select auth.uid()) and role = 'coordinator'
  ) then
    raise exception 'Coordinator access required' using errcode = '42501';
  end if;

  with active_semester as (
    select id, name, start_date, end_date, registration_open
    from public.semesters
    where id = (select id from public.semesters where is_active is true)
  ), enrolled as (
    select distinct enrollment.student_id, enrollment.semester_id
    from public.student_semesters enrollment
    join active_semester semester on semester.id = enrollment.semester_id
    join public.users student on student.id = enrollment.student_id and student.role = 'student'
  ), duration_counts as (
    select
      count(*) filter (where enrollment.duration_weeks = 18)::int as week_18,
      count(*) filter (where enrollment.duration_weeks = 24)::int as week_24,
      count(*) filter (where enrollment.duration_weeks is null)::int as unset
    from public.student_semesters enrollment
    join active_semester semester on semester.id = enrollment.semester_id
    join public.users student on student.id = enrollment.student_id and student.role = 'student'
  ), placement_and_checklist as (
    select count(*) as total,
      count(*) filter (where exists (
        select 1 from public.job_applications application
        where application.student_id = enrolled.student_id
          and application.semester_id = enrolled.semester_id and application.status = 'Accepted'
      )) as placed,
      count(*) filter (where exists (
        select 1 from public.checklist_templates template
        where template.semester_id = enrolled.semester_id and template.required is true
          and not exists (
            select 1 from public.student_checklists item
            where item.student_id = enrolled.student_id
              and item.checklist_item_id = template.id and item.is_completed is true
          )
      )) as missing_checklists
    from enrolled
  ), weekly_counts as (
    select logbook.week_end_date as ends_on, count(*) as total,
      count(*) filter (where logbook.is_submitted is true) as submitted,
      case when min(logbook.week_number) = max(logbook.week_number)
        then min(logbook.week_number) end as week_number
    from public.weekly_logbook_tracking logbook
    join active_semester semester on semester.id = logbook.semester_id
    join public.users student on student.id = logbook.student_id and student.role = 'student'
    where logbook.week_end_date <= today + 6
    group by logbook.week_end_date
  ), current_week as (
    select ends_on, total, submitted from weekly_counts
    where ends_on >= today
    order by ends_on
    limit 1
  ), trend as (
    select * from weekly_counts
    where ends_on <= coalesce((select ends_on from current_week), today - 1)
    order by ends_on desc
    limit 6
  )
  select jsonb_build_object(
    'semesterName', coalesce((select name from active_semester), 'No Active Semester Set'),
    'semester', (select jsonb_build_object('id', id, 'startDate', start_date,
      'endDate', end_date, 'registrationOpen', registration_open) from active_semester),
    'totalStudents', placement.total,
    'placedStudents', placement.placed,
    'unplacedStudents', placement.total - placement.placed,
    'placementPercentage', case when placement.total > 0
      then round(placement.placed * 100.0 / placement.total)::integer else null end,
    'studentsMissingChecklists', placement.missing_checklists,
    'durationCounts', jsonb_build_object(
      '18', duration.week_18,
      '24', duration.week_24,
      'unset', duration.unset
    ),
    'logbookSummary', jsonb_build_object(
      'weekStart', week.ends_on - 6,
      'weekEnd', week.ends_on,
      'total', coalesce(week.total, 0),
      'submitted', coalesce(week.submitted, 0),
      'pending', coalesce(week.total - week.submitted, 0)
    ),
    'logbookTrend', coalesce((
      select jsonb_agg(jsonb_build_object(
        'weekEnd', trend.ends_on,
        'weekNumber', trend.week_number,
        'submitted', trend.submitted,
        'overdue', case when trend.ends_on < today then trend.total - trend.submitted else 0 end,
        'pending', case when trend.ends_on >= today then trend.total - trend.submitted else 0 end
      ) order by trend.ends_on)
      from trend
    ), '[]'::jsonb),
    'overdueLogbooks', coalesce((
      select sum(total - submitted) from weekly_counts where ends_on < today
    ), 0)
  ) into result
  from placement_and_checklist placement
  cross join duration_counts duration
  left join current_week week on true;

  return result;
end;
$$;
