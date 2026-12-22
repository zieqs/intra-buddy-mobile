-- Add INTRA duration to academic programmes and reconcile the catalogue with
-- the supplied canonical programme list.
--
-- Applied to the shared project as migration 20261222114534.

alter table public.academic_programmes
  add column if not exists intra_duration_weeks integer;

-- Reconcile the existing catalogue with the supplied canonical programme list.
update public.academic_programmes
set programme_short_name = case programme_short_name
      when 'BCA1' then 'BCA'
      when 'BIMD1' then 'BIMD'
      when 'BSE2' then 'BSE'
      when 'DNET' then 'DCNET'
      else programme_short_name
    end,
    updated_at = now()
where institute = 'MIIT'
  and programme_short_name in ('BCA1', 'BIMD1', 'BSE2', 'DNET');

update public.academic_programmes
set is_active = false,
    updated_at = now()
where institute = 'MIIT'
  and programme_code = 'A29'
  and programme_short_name = 'BCT';

update public.users u
set programme_short_name = p.programme_short_name,
    updated_at = now()
from public.academic_programmes p
where u.institute = p.institute
  and u.programme_code = p.programme_code
  and u.level_of_study = p.level_of_study
  and u.role = 'student'
  and p.institute = 'MIIT'
  and p.programme_short_name in ('BCA', 'BIMD', 'BSE', 'DCNET')
  and u.programme_short_name in ('BCA1', 'BIMD1', 'BSE2', 'DNET');

insert into public.academic_programmes
  (institute, programme_code, programme_short_name, level_of_study, intra_duration_weeks)
values
  ('MIIT', 'BNS', 'BNS', 'BACHELOR', 24),
  ('MIIT', 'BCE', 'BCE', 'BACHELOR', 24),
  ('MIIT', 'BCM', 'BCM', 'BACHELOR', 18),
  ('MIIT', 'BCSS', 'BCSS', 'BACHELOR', 18),
  ('MIIT', 'BIOT', 'BIOT', 'BACHELOR', 18)
on conflict (institute, programme_code, level_of_study)
do update set
  programme_short_name = excluded.programme_short_name,
  intra_duration_weeks = excluded.intra_duration_weeks,
  updated_at = now();

update public.academic_programmes
set intra_duration_weeks = case
      when upper(btrim(programme_short_name)) in ('BNS', 'BCE') then 24
      else 18
    end
where intra_duration_weeks is null
   or intra_duration_weeks is distinct from case
      when upper(btrim(programme_short_name)) in ('BNS', 'BCE') then 24
      else 18
    end;

do $$
begin
  if exists (
    select 1 from public.academic_programmes
    where intra_duration_weeks is null or intra_duration_weeks not in (18, 24)
  ) then
    raise exception 'All academic_programmes rows need intra_duration_weeks of 18 or 24';
  end if;
end $$;

alter table public.academic_programmes
  alter column intra_duration_weeks set not null;

alter table public.academic_programmes
  drop constraint if exists academic_programmes_intra_duration_weeks_check;
alter table public.academic_programmes
  add constraint academic_programmes_intra_duration_weeks_check
  check (intra_duration_weeks in (18, 24));

drop function if exists public.get_academic_options();
create function public.get_academic_options()
returns table (
  id integer,
  institute text,
  programme_code text,
  programme_short_name text,
  level_of_study text,
  intra_duration_weeks integer
)
language sql
stable
security definer
set search_path = ''
as $$
  select
    p.id,
    p.institute,
    p.programme_code,
    p.programme_short_name,
    p.level_of_study,
    p.intra_duration_weeks
  from public.academic_programmes p
  where p.is_active
  order by p.institute, p.programme_short_name, p.programme_code;
$$;

revoke all on function public.get_academic_options() from public;
grant execute on function public.get_academic_options() to anon, authenticated;
