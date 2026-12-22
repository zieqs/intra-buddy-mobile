# INTRA Duration Modes (Supabase + Mobile) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Support 18-week and 24-week INTRA modes inside one semester, with duration derived from a student's programme, server-generated logbook weeks, and a dynamic mobile journey/logbook.

**Architecture:** One `semesters` row per intake; `student_semesters.duration_weeks` is the per-student fact derived from `academic_programmes.intra_duration_weeks`. A private SQL helper applies a programme, sets dates, and tops up `weekly_logbook_tracking` idempotently. Mobile reads duration/dates from the enrollment and stops seeding weeks.

**Tech Stack:** Supabase PostgreSQL (PL/pgSQL, RLS), Dart/Flutter, Riverpod, go_router, mocktail widget/unit tests, Supabase MCP/SQL migrations.

**Spec:** `docs/design/2026-12-22-intra-duration-modes-design.md` (companion handoff: `docs/design/2026-12-22-intra-duration-modes-agent-handoff.md`)

**Scope:** Shared Supabase migration + Flutter mobile app in this repo. The web dashboard lives in the partner repo and follows the handoff doc; its API consumes the additive database changes planned here.

## Global Constraints

- One `semesters` row per intake; never create a second semester for the other mode.
- Both modes start at `semesters.start_date`; week `N` ends `start_date + 7*N` days; 18-week ends `+126` days, 24-week ends `+168` days.
- Duration values are exactly `18` or `24`.
- Mapping: 24 weeks for `BNS`, `BCE`; 18 weeks for `BSE`, `BCM`, `BCSS`, `BIMD`, `BCA`, `BIOT`, `BGD`, `DIT`, `DIM`, `DIA`, `DCNET`.
- `semesters.end_date` remains the overall intake end (24-week end when both modes run).
- `student_semesters.duration_weeks` is authoritative per student; placement date columns are derived copies.
- Applying a programme creates missing `weekly_logbook_tracking` rows `1..duration_weeks`, never overwrites existing rows, and rejects shortening when an existing submitted week would fall outside the new duration.
- Checklist templates remain shared per semester.
- Students cannot self-change programme after setting it; only Super Coordinators correct it with an audited reason, for the selected semester only.
- Do not run `supabase db push`; the shared live project is the source of truth and migration histories drift. Apply as recorded migration(s) and commit the same SQL files to both repos.
- Catalogue data gate: do not apply the schema/data migration until the catalogue owner supplies official missing programme rows (at minimum BNS, BCE for 24 weeks; missing non-ETAC rows for 18 weeks) and confirms existing 9 active rows are 18-week. Do not guess codes/levels.
- No client-side week seeding in the new mobile app; keep existing `weekly_logbook_tracking` INSERT grants for old-app rollout compatibility.

## Review Focus

- **Student already has a programme but missing duration/weeks:** `complete_academic_profile` with the same programme must repair by re-running the helper and the mobile gate must refresh. Tests: Task 2 SQL checks, Task 8 gate test.
- **24 → 18 programme correction with submitted later week:** reject, leave rows/submissions untouched. Test: Task 3 SQL checks.
- **Legacy 14-week account / old-app signup:** applying 18/24 tops up rows 15–24 and preserves existing submitted state. Test: Task 2 SQL checks.
- **18-week student after week 18:** journey uses placement end (not 24-week semester end), so after-chapter unlocks on time and no week 19+ rows/reminders exist. Tests: Task 7 domain/provider/reminder tests.
- **Programme options offline/empty during signup or gate:** no submit with missing selection, retry available, no stale state on account switch. Tests: Task 5/8 widget tests.

---

### Task 1: Add programme duration and expose it to signup

**Files:**
- Create: `supabase/migrations/20261222090001_academic_programme_duration.sql`
- Modify: `supabase/README.md` (record migration once applied)

**Interfaces:**
- `public.academic_programmes.intra_duration_weeks integer not null check (intra_duration_weeks in (18, 24))`
- `public.get_academic_options()` returns `(id integer, institute text, programme_code text, programme_short_name text, level_of_study text, intra_duration_weeks integer)`, executable by `anon` and `authenticated`.

- [ ] **Step 1: Pre-flight catalogue check (blocking external input)**

Run in Supabase SQL:
```sql
select id, institute, programme_code, programme_short_name, level_of_study, is_active
from public.academic_programmes
order by institute, programme_short_name;
```
Confirm with the catalogue owner:
- the 9 existing active short names (`BCA1, BCT, BGD, BIMD1, BSE2, DIA, DIM, DIT, DNET`) are active 18-week rows;
- official `(institute, programme_code, programme_short_name, level_of_study)` rows for missing programmes (at least BNS, BCE at 24; plus BCM, BCSS, BIOT, etc. at 18).
Do not continue to Step 3–4 without this confirmation.

- [ ] **Step 2: Write the migration**

Create the SQL file. It must:
```sql
alter table public.academic_programmes
  add column if not exists intra_duration_weeks integer;

-- Set durations for existing rows from the confirmed catalogue mapping.
update public.academic_programmes
set intra_duration_weeks = case
  when upper(btrim(programme_short_name)) in ('BNS', 'BCE') then 24
  else 18
end
where intra_duration_weeks is null;

-- Insert confirmed missing programmes supplied by the catalogue owner.
insert into public.academic_programmes
  (institute, programme_code, programme_short_name, level_of_study, intra_duration_weeks)
values
  -- replace with confirmed rows before applying:
  -- ('MIIT', '<code>', 'BNS', 'BACHELOR', 24),
  -- ('MIIT', '<code>', 'BCE', 'BACHELOR', 24),
  -- ...
on conflict (institute, programme_code, level_of_study)
do update set
  programme_short_name = excluded.programme_short_name,
  intra_duration_weeks = excluded.intra_duration_weeks,
  updated_at = now();

do $$
begin
  if exists (select 1 from public.academic_programmes where intra_duration_weeks is null) then
    raise exception 'All academic_programmes rows need intra_duration_weeks';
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
  select p.id, p.institute, p.programme_code, p.programme_short_name,
         p.level_of_study, p.intra_duration_weeks
  from public.academic_programmes p
  where p.is_active
  order by p.institute, p.programme_short_name, p.programme_code;
$$;

revoke all on function public.get_academic_options() from public;
grant execute on function public.get_academic_options() to anon, authenticated;
```

- [ ] **Step 3: Apply and verify**

Apply as a recorded migration (after Step 1 confirmation; coordinate with the web partner; do not `db push`). Verify:
```sql
select programme_short_name, intra_duration_weeks
from public.academic_programmes
where is_active
order by 1;
select * from public.get_academic_options();
```
Expected: no null durations; every value is 18 or 24; BNS/BCE = 24; all listed non-ETAC programmes = 18; RPC returns the duration column and remains executable as `anon`.

- [ ] **Step 4: Commit**

```bash
git add supabase/migrations/20261222090001_academic_programme_duration.sql supabase/README.md
git commit -m "feat(db): add INTRA duration to academic programmes"
```

---

### Task 2: Programme application helper, profile repair RPC, signup trigger, backfill

**Files:**
- Create: `supabase/migrations/20261222090002_apply_programme_to_enrollment.sql`
- Modify: `supabase/README.md`

**Interfaces:**
- `private.apply_programme_to_student(p_student_id uuid, p_programme_id integer, p_semester_id integer default null) returns void` (security definer, `search_path = ''`, no public execute).
- `public.complete_academic_profile(p_programme_id integer) returns void` (existing signature; authenticated only).
- `private.handle_new_user() returns trigger` (existing trigger function; reads optional `programme_id` metadata).

- [ ] **Step 1: Write the migration — helper**

Implement helper with the design rules:
- Require active programme; active student user exists (`role = 'student'`).
- Update `public.users` institute/programme_code/programme_short_name/level_of_study from the programme + `updated_at = now()`.
- Resolve target enrollment: explicit `p_semester_id` must have a `student_semesters` row or raise (`P0002`); when null choose the student's enrollment in the newest registration-open/active semester, else most recent semester. If none exists, keep the profile update and return.
- Read old `duration_weeks` and new `intra_duration_weeks`.
- If shorter and any `weekly_logbook_tracking` row for that student/semester has `week_number > new duration and is_submitted = true`, raise domain error `using errcode = 'P0409', message = 'Submitted logbook weeks fall outside the new duration'`.
- Else delete unsubmitted rows for that enrollment above the new duration.
- Update `student_semesters.duration_weeks`, `placement_start_date = semesters.start_date`, `placement_end_date = semesters.start_date + (7 * duration)`.
- Insert missing rows with `generate_series(1, new_duration)`, `week_end_date = semester.start_date + 7 * week_number`, `is_submitted = false`, `on conflict (student_id, semester_id, week_number) do nothing`.

- [ ] **Step 2: Update `complete_academic_profile` and `handle_new_user`**

`complete_academic_profile(p_programme_id)`:
- authenticate `auth.uid()` and require student role;
- require active programme;
- if user academic fields are all null → call helper with `p_semester_id => null`;
- else if the user's institute/code/short name/level match the programme exactly → call helper again (repair path);
- else raise `P0409` with `'Your programme is already set. Contact your coordinator to change it.'`;
- keep `revoke all ... from public, anon; grant execute ... to authenticated`.

`private.handle_new_user()`:
- preserve existing hardened insert/upsert (role forced student) and open-semester enrollment block;
- safely parse `new.raw_user_meta_data->>'programme_id'` as integer (invalid/absent → null);
- if an active programme matches, write its canonical academic fields into `public.users`;
- after enrollment insert, if programme valid call the helper with the new student id, programme id, and the chosen semester id if enrollment exists (otherwise null).

- [ ] **Step 3: Add backfill**

In the same migration, loop over `student_semesters` rows joined to active users whose `institute/programme_code/level_of_study/programme_short_name` exactly match an active `academic_programmes` row, and whose semester is currently `is_active` or `registration_open`. Call the helper with that enrollment's semester id. Do not touch closed historical semesters, unmatched/demo accounts, or delete any rows.

- [ ] **Step 4: Verify with SQL checks**

After applying, verify:
```sql
select p.proname, has_function_privilege('anon', p.oid, 'execute') as anon_exec,
       has_function_privilege('authenticated', p.oid, 'execute') as auth_exec
from pg_proc p join pg_namespace n on n.oid = p.pronamespace
where n.nspname in ('public','private')
  and p.proname in ('complete_academic_profile','handle_new_user');
```
Expected: `complete_academic_profile` anon false/auth true; helper is not exposed in public.

Use a rolled-back transaction (`begin; ... rollback;`) against an active-semester test/demo student:
- apply an 18-week programme → 18 rows, row 18 `week_end_date = semester.start_date + 126 days` (2027-03-01 → 2027-07-05);
- apply a 24-week programme to a ledger with existing 14 rows (one submitted) → 24 rows, week 14 submitted flag/timestamp unchanged, week 24 ends start + 168 days (2027-03-01 → 2027-08-16);
- apply 24 then 18 with weeks 19–24 unsubmitted → rows 19–24 deleted; mark week 20 submitted first and re-test → raises `P0409`; rollback.

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/20261222090002_apply_programme_to_enrollment.sql supabase/README.md
git commit -m "feat(db): apply programme duration and seed logbook weeks"
```

---

### Task 3: Coordinator programme correction and dashboard duration counts

**Files:**
- Create: `supabase/migrations/20261222090003_programme_management_and_dashboard.sql`
- Modify: `supabase/README.md`

**Interfaces:**
- `public.manage_student_record(p_actor_id uuid, p_super boolean, p_student_id uuid, p_semester_id integer, p_action text, p_payload jsonb, p_entry_id integer default null) returns jsonb` accepts `p_action = 'programme'` with payload keys `reason`, `programme_id`.
- `public.get_coordinator_dashboard() returns jsonb` adds `durationCounts: { "18": int, "24": int, "unset": int }`.

- [ ] **Step 1: Write the migration**

Create the migration containing:
- Full `create or replace function public.manage_student_record(...)` copied from the live definition, adding a `programme` branch:
  - existing `p_super`/coordinator check and 1–2000 char reason requirement;
  - validate payload keys only `reason` and `programme_id`; parse integer programme id;
  - verify student and semester exist;
  - snapshot before value (four academic user fields + that enrollment's `duration_weeks`);
  - call `private.apply_programme_to_student(p_student_id, v_programme_id, p_semester_id)`;
  - snapshot after value; insert `student_management_audit` row with action `'programme'`, target id student id, reason, before/after.
  - Leave existing `profile`, `application`, `checklist`, `review` branches unchanged.
- Full `create or replace function public.get_coordinator_dashboard()` copied from live, adding a `duration_counts` CTE:
```sql
duration_counts as (
  select
    count(*) filter (where enrollment.duration_weeks = 18)::int as week_18,
    count(*) filter (where enrollment.duration_weeks = 24)::int as week_24,
    count(*) filter (where enrollment.duration_weeks is null)::int as unset
  from public.student_semesters enrollment
  join active_semester semester on semester.id = enrollment.semester_id
  join public.users student on student.id = enrollment.student_id and student.role = 'student'
)
```
and JSON key `'durationCounts', jsonb_build_object('18', dc.week_18, '24', dc.week_24, 'unset', dc.unset)` via cross join to `duration_counts dc`.

- [ ] **Step 2: Apply and verify**

Verify SQL:
- as a super-coordinator actor/student in a rolled-back transaction, call `manage_student_record` action `programme`; confirm `users` academic fields, enrollment duration, logbook top-up, and audit `before_value`/`after_value` including duration;
- verify non-super/empty reason still rejects; verify another semester's enrollment is unchanged;
- call `get_coordinator_dashboard()` and assert `durationCounts` has 18/24/unset keys matching a manual count query against active-semester enrollments.

- [ ] **Step 3: Commit**

```bash
git add supabase/migrations/20261222090003_programme_management_and_dashboard.sql supabase/README.md
git commit -m "feat(db): add audited programme corrections and duration counts"
```

---

### Task 4: Mobile academic-profile domain, data, providers

**Files:**
- Create: `lib/src/features/academic_profile/domain/entities/academic_programme.dart`
- Create: `lib/src/features/academic_profile/domain/repositories/academic_profile_repository.dart`
- Create: `lib/src/features/academic_profile/data/datasources/academic_profile_remote_datasource.dart`
- Create: `lib/src/features/academic_profile/data/repositories/academic_profile_repository_impl.dart`
- Create: `lib/src/features/academic_profile/presentation/providers/academic_profile_provider.dart`
- Test: `test/src/features/academic_profile/domain/academic_programme_test.dart`
- Test: `test/src/features/academic_profile/data/repositories/academic_profile_repository_impl_test.dart`

**Interfaces:**
```dart
class AcademicProgramme {
  const AcademicProgramme({required this.id, required this.institute,
    required this.programmeCode, required this.programmeShortName,
    required this.levelOfStudy, required this.intraDurationWeeks});
  final int id; final String institute; final String programmeCode;
  final String programmeShortName; final String levelOfStudy;
  final int intraDurationWeeks;
  DateTime placementEnd(DateTime startDate) =>
      startDate.add(Duration(days: 7 * intraDurationWeeks));
}

abstract class AcademicProfileRepository {
  Future<Result<List<AcademicProgramme>>> loadProgrammes();
  Future<Result<void>> completeProfile(int programmeId);
}

final academicProfileRepositoryProvider = Provider<AcademicProfileRepository>;
final academicProgrammesProvider = FutureProvider<List<AcademicProgramme>>;
```
Datasource uses `supabase.rpc('get_academic_options')` and
`supabase.rpc('complete_academic_profile', params: {'p_programme_id': programmeId})`.

- [ ] **Step 1: Write failing tests**

Add tests asserting:
- parsing a row with `intra_duration_weeks: 24` maps all fields;
- `placementEnd(DateTime(2027,3,1))` is `DateTime(2027,7,5)` for 18 weeks and `DateTime(2027,8,16)` for 24 weeks;
- repository maps RPC list and returns `Right`; maps thrown errors to `Left(ServerFailure(...))`; `completeProfile` delegates with `programmeId` and maps failures.

Run: `flutter test test/src/features/academic_profile` → fails (files missing).

- [ ] **Step 2: Implement domain/data/providers**

Implement files above; map `id`, `institute`, `programme_code`, `programme_short_name`, `level_of_study`, `intra_duration_weeks`; use `PostgrestException` message in `ServerFailure` for completion errors, other exceptions → `ServerFailure(e.toString())`.

- [ ] **Step 3: Run tests and commit**

Run: `flutter test test/src/features/academic_profile` → passes.
```bash
git add lib/src/features/academic_profile test/src/features/academic_profile
git commit -m "feat(mobile): add academic programme data layer"
```

---

### Task 5: Signup programme step and programme metadata

**Files:**
- Create: `lib/src/features/academic_profile/presentation/widgets/programme_picker.dart`
- Modify: `lib/src/core/services/auth_service.dart`
- Modify: `lib/src/features/auth/domain/repositories/auth_repository.dart`
- Modify: `lib/src/features/auth/data/datasources/auth_remote_datasource.dart`
- Modify: `lib/src/features/auth/data/repositories/auth_repository_impl.dart`
- Modify: `lib/src/features/auth/presentation/providers/auth_controller.dart`
- Modify: `lib/src/features/auth/presentation/screens/signup_screen.dart`
- Test: `test/src/features/auth/presentation/screens/signup_screen_test.dart`
- Test: `test/src/features/auth/data/repositories/auth_repository_impl_test.dart`
- Test: `test/src/features/auth/presentation/providers/auth_controller_test.dart`
- Test: `test/src/features/academic_profile/presentation/widgets/programme_picker_test.dart`

**Interfaces:**
- `ProgrammePicker({required List<AcademicProgramme> programmes, required AcademicProgramme? selected, required ValueChanged<AcademicProgramme?> onChanged, DateTime? semesterStart})`.
  Option label: `'${p.programmeShortName} — ${p.intraDurationWeeks} weeks'`.
  Selected detail: `'24 weeks'`/`'18 weeks'`; when `semesterStart != null`, show `'Ends ${formatSemesterDate(selected.placementEnd(semesterStart))}'`.
- `AuthService.signUpStudent(..., required int programmeId)` adds `'programme_id': programmeId` to `data`.
- `AuthRepository.signUp`, `AuthRemoteDataSource.signUp`, `AuthController.signUp` all take `required int programmeId`.

- [ ] **Step 1: Write failing tests**

Update signup tests for 3 steps and add:
- after About You, programme options load; selecting `BSE — 18 weeks` (start 2027-03-01 open semester) shows `18 weeks` and `Ends 5 Jul 2027`; selecting `BNS — 24 weeks` shows `Ends 16 Aug 2027`;
- tapping NEXT with no programme shows `Please select your programme` and stays on `Your Programme`;
- BACK from programme returns to About You; NEXT after selection shows `Secure Your Account`;
- `AuthController.signUp` forwards `programmeId` to repository (mocktail verify);
- `AuthRepositoryImpl.signUp` forwards `programmeId` to datasource.

- [ ] **Step 2: Implement picker and signup flow**

- Add programme step between About You and Security (`_stepIndex` 0/1/2, `StepIndicator(totalSteps: 3)`, field selection persisted when navigating back).
- Load options with `ref.watch(academicProgrammesProvider)`; show loading, retryable error `"Couldn't load programmes"`, and `Try again` invalidating provider. Keep NEXT blocked on missing selection or options error.
- Pass `programmeId: _selectedProgramme!.id` to `authControllerProvider.notifier.signUp`.
- Plumb `programmeId` through service/repo/datasource/controller.

- [ ] **Step 3: Run tests and commit**

Run: `flutter test test/src/features/auth test/src/features/academic_profile/presentation/widgets/programme_picker_test.dart` → passes.
```bash
git add lib/src/features/academic_profile/presentation/widgets/programme_picker.dart lib/src/core/services/auth_service.dart lib/src/features/auth test/src/features/auth test/src/features/academic_profile/presentation/widgets/programme_picker_test.dart
git commit -m "feat(mobile): collect programme during signup"
```

---

### Task 6: Enrollment duration and derived placement end

**Files:**
- Modify: `lib/src/features/enrollment/domain/entities/enrollment.dart`
- Modify: `lib/src/features/enrollment/data/enrollment_remote_datasource.dart`
- Test: `test/src/features/enrollment/data/enrollment_row_test.dart`
- Test: `test/src/features/enrollment/data/enrollment_remote_datasource_test.dart`

**Interfaces:**
- `Enrollment` adds optional `final int? durationWeeks;` constructor parameter.
- `DateTime get placementEnd` returns `startDate.add(Duration(days: 7 * durationWeeks!))` when set, else `endDate`.
- `enrollmentFromRow(Map<String,dynamic> row, {int? durationWeeks})`.
- `fetchCurrentEnrollment` selects `semester_id, duration_weeks` from `student_semesters`, maps duration by semester id onto semester rows.

- [ ] **Step 1: Write failing tests**

- `enrollmentFromRow` maps `durationWeeks`; `placementEnd` for duration 18/24 and fallback when null.
- Datasource with MockClient: `/student_semesters` returns `{semester_id: 2, duration_weeks: 24}` and `/semesters` returns start 2027-03-01/end 2027-08-16; expect `durationWeeks == 24`, `placementEnd == DateTime(2027,8,16)`. Add a second case `duration_weeks: 18` with semester end later; expect `placementEnd == DateTime(2027,7,5)`.

- [ ] **Step 2: Implement and pass tests**

Update entity and datasource as above; keep `openSemester()` mapping with `durationWeeks: null`.

- [ ] **Step 3: Run tests and commit**

Run: `flutter test test/src/features/enrollment` → passes.
```bash
git add lib/src/features/enrollment test/src/features/enrollment
git commit -m "feat(mobile): expose enrollment duration and placement end"
```

---

### Task 7: Remove client week seeding and use placement end in journey

**Files:**
- Modify: `lib/src/features/logbook/data/datasources/logbook_remote_datasource.dart`
- Modify: `lib/src/features/journey/presentation/providers/journey_provider.dart`
- Test: `test/src/features/logbook/data/datasources/logbook_remote_datasource_test.dart`
- Test: `test/src/features/journey/presentation/providers/journey_provider_test.dart`
- Test: `test/src/features/journey/domain/journey_phase_test.dart` (or new domain test)
- Test: `test/src/features/logbook/presentation/logbook_reminder_planner_test.dart`

**Interfaces:**
- `LogbookRemoteDataSource.loadWeeks()` becomes read-only: no `List.generate`, no upsert/POST; returns existing rows (same as `loadExistingWeeks`).
- Journey `SemesterInfo.end` (passed as `semesterEnd` to `buildJourney`) uses `enrollment.placementEnd`, not `enrollment.endDate`.

- [ ] **Step 1: Write failing tests**

- Datasource MockClient test: GET empty `weekly_logbook_tracking` returns empty and makes no POST/PUT/PATCH request; GET rows returns them and makes no write request.
- Journey provider test with fake enrollment repo returning 18-week Enrollment (start 2027-03-01, end 2027-08-16) and 18 logbook weeks: assert `journey.semesterEnd == DateTime(2027,7,5)`; a checklist after item with date/phase is no longer locked after 2027-07-05.
- Domain test: 18-week journey at `now = 2027-07-06` has `anchorKind == JourneyChapterKind.after`.
- Reminder planner test: weeks 18 and 24 both produce reminders within existing ID range (week 18 and 24 scheduled).

- [ ] **Step 2: Implement and pass tests**

Remove seeding code; keep both load methods read-only. Update `journey_provider.dart` `_toSemesterInfo` `end: enrollment.placementEnd` and comment (remove 14-week seeding comment).

- [ ] **Step 3: Run tests and commit**

Run: `flutter test test/src/features/logbook test/src/features/journey` → passes.
```bash
git add lib/src/features/logbook/data/datasources/logbook_remote_datasource.dart lib/src/features/journey/presentation/providers/journey_provider.dart test/src/features/logbook test/src/features/journey
git commit -m "feat(mobile): read server logbook weeks and honor duration end"
```

---

### Task 8: Academic-profile gate and completion screen

**Files:**
- Create: `lib/src/features/academic_profile/presentation/academic_profile_gate.dart`
- Create: `lib/src/features/academic_profile/presentation/screens/academic_profile_screen.dart`
- Modify: `lib/src/app/router.dart`
- Test: `test/src/features/academic_profile/presentation/academic_profile_gate_test.dart`
- Test: `test/src/features/academic_profile/presentation/screens/academic_profile_screen_test.dart`

**Interfaces:**
- `AcademicProfileGate({required Widget child})`; watches `currentEnrollmentProvider`; returns `child` when enrollment null or `durationWeeks != null`; otherwise returns `AcademicProfileScreen(enrollment: enrollment)`.
- `AcademicProfileScreen({required Enrollment enrollment})` uses `ProgrammePicker`, calls `academicProfileRepositoryProvider.completeProfile(selected.id)`; on success `ref.invalidate(currentEnrollmentProvider)`; shows `Continue` button and error `"We couldn't save your programme. Check your connection and try again, or contact your coordinator."`.

- [ ] **Step 1: Write failing tests**

- Gate tests: with `durationWeeks: 24` shows child; with `durationWeeks: null` shows programme chooser and not child.
- Screen test with fake repository: shows options from overridden `academicProgrammesProvider`; selecting option, tapping `Continue` calls `completeProfile(id)`; loading disables button; success invalidation path visible (child gate or repository call verified); failure shows the error text and leaves selection.
- Widget test for offline options shows retry action.

- [ ] **Step 2: Implement gate, screen, router wrap**

In `router.dart`, wrap shell builder:
```dart
return EnrollmentGate(
  child: AcademicProfileGate(
    child: StudentShell(navigationShell: navigationShell),
  ),
);
```
Use current enrollment start date for the end-date preview. Keep existing EnrollmentGate behavior/order.

- [ ] **Step 3: Run tests and commit**

Run: `flutter test test/src/features/academic_profile test/src/app` → passes.
```bash
git add lib/src/features/academic_profile lib/src/app/router.dart test/src/features/academic_profile
git commit -m "feat(mobile): gate students until programme is complete"
```

---

### Task 9: Show programme and mode in profile/session card

**Files:**
- Modify: `lib/src/features/profile/domain/entities/student_profile.dart`
- Modify: `lib/src/features/profile/data/repositories/profile_repository_impl.dart`
- Modify: `lib/src/features/profile/presentation/screens/profile_screen.dart`
- Modify: `lib/src/features/enrollment/presentation/widgets/semester_card.dart`
- Test: `test/src/features/profile/presentation/profile_screen_test.dart`
- Test: `test/src/features/enrollment/presentation/widgets/semester_card_test.dart`

**Interfaces:**
- `StudentProfile` adds optional `final String? programmeShortName;`.
- Repository maps `data['programme_short_name']` in `loadProfile` and `updateProfile`.
- `SemesterCard` renders `'${enrollment.durationWeeks}-week mode'` when duration is non-null; profile shows a `Programme` field (`programmeShortName ?? 'Not set'`).

- [ ] **Step 1: Write failing tests**

- SemesterCard test with `durationWeeks: 24` shows `24-week mode`; with null shows no mode text.
- Profile test with `programmeShortName: 'BSE'` shows `Programme` and `BSE`.

- [ ] **Step 2: Implement and pass tests**

Add model/repository field, profile row, and card line.

- [ ] **Step 3: Run tests and commit**

Run: `flutter test test/src/features/profile test/src/features/enrollment` → passes.
```bash
git add lib/src/features/profile lib/src/features/enrollment/presentation/widgets/semester_card.dart test/src/features/profile test/src/features/enrollment
git commit -m "feat(mobile): display programme and INTRA mode"
```

---

### Task 10: Final verification

**Files:** none new (fix any failing tests/analyzer issues)

- [ ] **Step 1: Format**

Run: `dart format lib test`

- [ ] **Step 2: Full test suite + analyzer**

Run: `flutter test` and `dart analyze`
Expected: all tests pass, analyzer clean.

- [ ] **Step 3: Verify no stale 14-week assumptions**

Run: `rg -n "generate\\(14|of 14|1\\.\\.14|14 weeks|14-week" lib test` and confirm only intentional demo/history fixtures remain.

- [ ] **Step 4: Manual acceptance (after DB migration is applied)**

- Sign up with a 24-week programme → journey shows 24 weeks, last week ends start + 168 days; web directory shows 24 weeks.
- Sign up with an 18-week programme → journey shows 18 weeks, last week ends start + 126 days; after week 18 the journey is wrapping up; no week 19+ logbook/reminder; web shows 18 weeks.
- Existing legacy account missing duration → gate appears; selecting same programme repairs missing duration/weeks; dashboard/browser show updated rows.
- Coordinator programme correction on web writes audit row and updates weeks per rules.

- [ ] **Step 5: Final commit (if fixes needed)**

```bash
git add -A
git commit -m "chore: verify INTRA duration modes"
```
