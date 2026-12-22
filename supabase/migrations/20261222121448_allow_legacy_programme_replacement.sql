-- Allow students with legacy/unmatched academic programme values (for example
-- Demo Institute accounts) to replace them with a real active catalogue
-- programme. Students already belonging to an active catalogue programme still
-- cannot switch to a different one without a coordinator.
--
-- Applied to the shared project as migration 20261222121448.

create or replace function public.complete_academic_profile(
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
  elsif exists (
    select 1
    from public.academic_programmes p
    where p.is_active
      and p.institute = v_user.institute
      and p.programme_code = v_user.programme_code
      and p.programme_short_name = v_user.programme_short_name
      and p.level_of_study = v_user.level_of_study
  ) then
    raise exception 'Your programme is already set. Contact your coordinator to change it.'
      using errcode = 'P0409';
  else
    -- Legacy/unmatched programme values (for example Demo Institute) are
    -- replaced by a real active catalogue programme.
    perform private.apply_programme_to_student(auth.uid(), p_programme_id, p_semester_id);
  end if;
end;
$$;

revoke all on function public.complete_academic_profile(integer, integer) from public;
revoke all on function public.complete_academic_profile(integer, integer) from anon;
grant execute on function public.complete_academic_profile(integer, integer) to authenticated;
