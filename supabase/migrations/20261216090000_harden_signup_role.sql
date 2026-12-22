-- Prevent self-registration from choosing a privileged role.
--
-- The signup trigger previously copied `raw_user_meta_data.role` into
-- `public.users.role`, letting any client with the publishable key call the
-- Auth signup endpoint with `role=coordinator` / `role=super_coordinator`.
-- New rows are always students; privileged roles are assigned server-side by
-- the dashboard/admin tooling, never by signup metadata.
--
-- This builds on the newer web migration
-- `20261122021817_semester_registration_deadline.sql`, preserving its
-- registration-deadline guard, ordering, and row lock while removing the
-- client-controlled role.
--
-- Existing accounts should be audited separately:
--   select id, email, role from public.users
--   where role <> 'student';

create or replace function private.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.users (id, email, full_name, role, student_id, phone_number)
  values (
    new.id,
    new.email,
    coalesce(new.raw_user_meta_data->>'full_name', ''),
    'student',
    new.raw_user_meta_data->>'student_id',
    new.raw_user_meta_data->>'phone_number'
  )
  on conflict (id) do update
  set email = excluded.email,
      full_name = excluded.full_name,
      student_id = excluded.student_id,
      phone_number = excluded.phone_number,
      updated_at = now();

  insert into public.student_semesters (student_id, semester_id)
  select new.id, s.id
  from public.semesters s
  where s.registration_open
    and s.end_date >= (statement_timestamp() at time zone 'Asia/Kuala_Lumpur')::date
  order by s.start_date desc, s.id desc
  limit 1
  for share
  on conflict (student_id, semester_id) do nothing;

  return new;
end;
$$;

-- Keep the legacy public wrapper function safe as well in case anything still
-- references it.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.users (id, full_name, role, student_id, phone_number)
  values (
    new.id,
    coalesce(new.raw_user_meta_data->>'full_name', 'User'),
    'student',
    new.raw_user_meta_data->>'student_id',
    new.raw_user_meta_data->>'phone_number'
  );
  return new;
end;
$$;
