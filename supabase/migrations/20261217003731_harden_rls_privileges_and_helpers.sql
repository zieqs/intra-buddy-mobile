-- Tighten client insert policies on public.users: clients may only insert
-- their own row as a student, never a privileged role.
drop policy if exists users_insert_own on public.users;
create policy users_insert_own
  on public.users
  for insert
  to public
  with check (auth.uid() = id and role = 'student');

drop policy if exists managed_users_insert_academic_profile on public.users;
create policy managed_users_insert_academic_profile
  on public.users
  for insert
  to authenticated
  with check (
    id = auth.uid()
    and role = 'student'
    and institute is null
    and programme_code is null
    and programme_short_name is null
    and level_of_study is null
  );

-- Notifications: students may only change read/archive state. Remove anon
-- write privileges (RLS already denied them, but the grants were stale).
revoke insert, update, delete, truncate on table public.notifications from anon;
revoke update on table public.notifications from authenticated;
grant update (is_read, archived_at) on table public.notifications to authenticated;

-- Coordinator helper includes super_coordinator and pins search_path.
create or replace function public.is_coordinator()
returns boolean
language sql
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.users
    where id = (select auth.uid())
      and role in ('coordinator', 'super_coordinator')
  );
$$;

-- The open-registration RPC applies the same end-date rule as the signup
-- trigger so a stale registration_open row cannot promise enrollment.
create or replace function public.get_open_semester()
returns table (id int, name text, start_date date, end_date date)
language sql
stable
security definer
set search_path = ''
as $$
  select s.id, s.name, s.start_date, s.end_date
  from public.semesters s
  where s.registration_open
    and s.end_date >= (statement_timestamp() at time zone 'Asia/Kuala_Lumpur')::date
  order by s.start_date desc
  limit 1;
$$;

-- Only published FAQs are readable by students/anon; coordinators keep full
-- access through faqs_all_coordinator.
drop policy if exists faqs_select_all on public.faqs;
create policy faqs_select_all
  on public.faqs
  for select
  to public
  using (is_published = true);
