# INTRA Duration Modes (18-Week and 24-Week) — Design

Date: 2026-12-22
Status: Approved design
Scope: Shared Supabase backend, Flutter mobile app, and Nuxt web dashboard

## 1. Problem

INTRA has two modes that depend on the student's programme, and both can run
inside the same intake semester (for example, Semester March 2027):

- **24 weeks (ETAC):** BNS, BCE
- **18 weeks (Non-ETAC):** BSE, BCM, BCSS, BIMD, BCA, BIOT, BGD, DIT, DIM, DIA,
  DCNET

Both modes start on the **same day**. The 18-week mode ends six weeks earlier.
Today the system assumes one duration per semester: the mobile app seeds 14
logbook weeks, the journey uses the semester's end date, and the web dashboard
has no concept of a student's programme or mode. Adding a second mode must work
for both clients without splitting the intake into two semesters.

## 2. Goals

- Represent one intake (e.g. Semester March 2027) as one semester that contains
  both 18-week and 24-week students.
- Derive a student's duration from their academic programme, using one shared
  rule in the database for both clients.
- Make the mobile journey, logbook weeks, labels, and reminders follow the
  student's own duration and end date.
- Let the web dashboard identify each student's programme/mode, filter and
  report on both groups, and manage programme corrections with an audit trail.
- Keep existing submitted logbook rows during migration and rollout.

## 3. Non-goals

- Different start dates per mode or per programme. Both modes start on the
  semester start date.
- Durations other than 18 or 24 weeks.
- Per-mode checklist templates or different milestone lists. Templates remain
  semester-wide and shared (see Assumptions).
- Broadcast targeting by mode. Existing audience targeting is unchanged.
- Students changing their own programme after it is set.
- An admin CRUD page for the academic programme catalogue. Programme rows and
  their durations are seeded through migrations; the web dashboard reads them.
- Changing registration-open / active-semester semantics.

## 4. Approaches considered

### A. One semester + duration per enrollment (chosen)

Keep one `semesters` row per intake. Add a duration to each programme and
snapshot it onto the student's `student_semesters` row. Logbook rows and UI
derive from that enrollment duration.

Why it fits: it matches the shared schema already in the live database
(`academic_programmes`, `users` academic fields, `student_semesters.duration_weeks`,
`placement_start_date`, `placement_end_date`), keeps one active semester and one
registration-open semester, keeps reports in one place, and naturally supports
students switching programme before/exceptionally during the intake.

### B. Two semester rows per intake (rejected)

Create "March 2027 (24 Week)" and "March 2027 (18 Week)" as separate semesters.

Rejected because: only one semester may be `is_active`, only one may be
`registration_open`, the signup trigger and `get_open_semester()` assume a
single open row, templates and reports would split, and coordinators would see
two intake records for the same calendar period.

### C. Separate mode calendars / `semester_modes` table (rejected)

Model modes as child rows with their own start/end dates and map programmes to
them.

Rejected because the start date is shared and only two fixed durations exist;
per-enrollment duration plus the shared semester start is simpler. If modes ever
get different start dates, a mode row with dates would be the natural extension.

## 5. Confirmed rules and decisions

- Both modes start on `semesters.start_date`.
- Week *N* ends on `start_date + 7 × N` days (calendar dates, Malaysia local
  date semantics). This matches the existing week-1-end convention.
- For a semester starting 2027-03-01 (March 2027 example):
  - week 18 ends 2027-07-05
  - week 24 ends 2027-08-16
  - `semesters.end_date` is the overall end of the intake, i.e. the 24-week end
    (2027-08-16) when both modes are offered.
- Per-student end date = `semester.start_date + 7 × duration_weeks`.
- Programme → duration mapping:
  - `24` weeks: BNS, BCE (ETAC)
  - `18` weeks: BSE, BCM, BCSS, BIMD, BCA, BIOT, BGD, DIT, DIM, DIA, DCNET
- Programme catalogue reconciliation is required before seeding: the live
  `academic_programmes` table currently has 9 active MIIT rows with short names
  BCA1, BCT, BGD, BIMD1, BSE2, DIA, DIM, DIT, and DNET, and is missing several
  names from the list above (including the ETAC programmes BNS and BCE).
  None of the live rows is BNS or BCE, so all 9 are expected to be 18-week,
  but their official names/codes and active status must be confirmed with the
  catalogue owner. Add the missing programmes with their official codes/levels.
  Do not guess mappings between old and new short names; keep existing rows and
  codes unless the catalogue owner decides to rename/retire them.
- Logbook weeks are created by the **server**, not the app. `weekly_logbook_tracking`
  gets rows `1..duration_weeks` when a programme is applied to an enrollment.
- Students cannot change their own programme after setting it. A Super
  Coordinator can correct it with a required reason, audited in
  `student_management_audit`; the correction recalculates duration and logbook
  rows under the rules in §7.4.
- Existing `student_semesters.placement_start_date` / `placement_end_date` are
  derived copies (`semester.start_date`, `start_date + 7 × duration_weeks`) kept
  for existing consumers. They are not an independent source of truth and are
  not used to generate weeks.
- Checklist templates remain shared across modes for this change.

## 6. Current state (what this touches)

The shared live Supabase project already has groundwork from earlier migrations
(not all present in local repos):

- `academic_programmes` (institute, programme_code, programme_short_name,
  level_of_study, is_active) with RLS.
- `users` academic columns: `institute`, `programme_code`,
  `programme_short_name`, `level_of_study`.
- `student_semesters` columns: `duration_weeks` (nullable, check `> 0`),
  `placement_start_date`, `placement_end_date`, `is_registered`.
- `public.get_academic_options()` (pre-auth RPC, returns programme fields).
- `public.complete_academic_profile(p_programme_id)` (authenticated student,
  currently only fills empty `users` academic fields).
- `private.handle_new_user()` signup trigger enrolls students in the newest
  registration-open semester; it does not read programme data.
- `weekly_logbook_tracking` is unique on `(student_id, semester_id, week_number)`
  and currently has 14 seeded weeks per demo/UAT student.

Client code is still on the old model:

- Mobile: `logbook_remote_datasource.dart` seeds `List.generate(14, ...)`; journey
  reads semester `start_date`/`end_date` from `semesters`; signup has two steps
  and no programme selection; no mobile code calls the academic RPCs.
- Web: no code references `academic_programmes`, programme fields, or
  `duration_weeks`; `students.post.ts` creates accounts without a programme;
  semester cards show one `start_date`–`end_date`; dashboard/logbook queries and
  logbook screens are row-driven (so seeded row counts will flow through), but
  there is no mode visibility/filtering.

Current live test data includes demo accounts with non-catalogue programmes
("Demo Institute") and legacy `duration_weeks = 15`. Those values are not valid
modes and are test data; reset or reassign those accounts during UAT cleanup.

## 7. Data model and database behavior

### 7.1 `academic_programmes`

Add:

- `intra_duration_weeks integer not null check (intra_duration_weeks in (18, 24))`

Populate all active programme rows from the mapping in §5; add missing
programmes during catalogue reconciliation. A programme's duration is only
read when applying it to an enrollment.

Update `get_academic_options()` to return `intra_duration_weeks` alongside the
existing fields. Keep execute granted to `anon` and `authenticated` (signup
needs it before login). No direct anon table access is added.

### 7.2 `student_semesters`

Use the existing `duration_weeks` column as the per-student mode fact. It is
set only by server helpers from the programme's `intra_duration_weeks`.
Existing columns `placement_start_date`/`placement_end_date` are populated by
the same helper as derived copies:

- `placement_start_date = semesters.start_date`
- `placement_end_date = semesters.start_date + 7 × duration_weeks`

`is_registered` is not part of this design. Existing `duration_weeks > 0` check
may remain; helpers only write 18 or 24.

### 7.3 `weekly_logbook_tracking`

No new columns are needed. When a programme is applied to a student's
enrollment, generate rows for week numbers `1..duration_weeks`:

- `week_end_date = semester.start_date + 7 × week_number`
- `is_submitted = false` for new rows
- On conflict `(student_id, semester_id, week_number)`, do nothing — never
  overwrite an existing row's submission state/timestamps.

This is the single source of server-side week creation. The new mobile app
must stop seeding weeks (old clients can still seed during rollout — see §7.8).

### 7.4 Applying a programme (shared database behavior)

Implement one internal helper (e.g. in `private`, not exposed through
PostgREST) that accepts a student, a programme, and an optional target
semester. Both the student profile RPC and the coordinator correction path call
it. Behavior:

1. Validate the programme exists and is active; it has an
   `intra_duration_weeks`.
2. Update the student's `users` academic fields to the programme's canonical
   institute/code/short name/level.
3. Choose the target enrollment:
   - Coordinator path: the specified semester's `student_semesters` row.
   - Student path (`complete_academic_profile`): the enrollment in the
     registration-open semester if one exists, else the active semester's
     enrollment, else the student's most recent enrollment.
4. Read the old duration (if any) and the new duration from the programme.
   - If the new duration is **shorter** and any existing logbook row for that
     enrollment has `week_number > new duration` with `is_submitted = true`,
     reject the change (use a clear domain error; web shows a message asking the
     coordinator to resolve submitted weeks first).
   - Otherwise delete existing rows for that enrollment with
     `week_number > new duration` only when they are unsubmitted.
5. Set `student_semesters.duration_weeks` and derived placement dates.
6. Insert missing rows for weeks `1..new duration` using `on conflict do
   nothing`. This preserves earlier rows, including legacy 14-week rows and
   their submissions.
7. If the student has no enrollment (e.g. no open registration at signup), still
   store the academic fields; duration/weeks apply when an enrollment is later
   created (the same helper must run for that enrollment).

Duration changes do not retroactively update other students when a programme's
`intra_duration_weeks` changes; apply that to existing enrollments via the
coordinator correction path if needed. New enrollments use the new value.

Every application targets only the enrollment for the selected/current
semester (§7.6/§7.7), never other semesters the student may have attended.
This makes reapplying a programme a safe repair: it is idempotent, preserves
submissions, and tops up missing duration/week rows.

### 7.5 Signup trigger `private.handle_new_user`

Keep existing behavior and hardening: security definer, `search_path = ''`,
role forced to `student`, enrollment only when the newest open semester is
eligible, and `on conflict` safety. Extend it to:

- Read optional `programme_id` from `raw_user_meta_data` (the mobile signup and
  web Add Student flows will send it).
- Validate that id against active `academic_programmes`; copy canonical fields
  into the `public.users` insert/upsert. Treat the metadata as untrusted input —
  only use the id to look up the programme, never copy programme fields from
  metadata.
- If the programme is valid and an enrollment was created (or already existed),
  call the helper from §7.4 to set duration and generate weeks.
- If the id is missing or invalid, still create the account/enrollment without
  academic fields/duration; the app's academic-profile gate (or web) completes
  it later. Do not fail signup for a stale programme id.

Because this changes the hardened signup trigger, re-verify role escalation and
registration-window behavior.

### 7.6 `complete_academic_profile(p_programme_id)`

Update the existing authenticated RPC (security definer, `search_path = ''`,
execute revoked from public/anon):

- Validate a student caller and active programme.
- If the student's academic fields are all empty: apply the programme via the
  helper from §7.4.
- If the academic fields are already set:
  - same programme → still run the helper from §7.4 to repair a missing
    duration or missing week rows, then return success;
  - different programme → reject with a domain error telling them to contact a
    coordinator.
- Keep existing grants to `authenticated` only (not `anon`).

### 7.7 Coordinator programme correction

Extend the existing audited management path (`manage_student_record` /
`student_management_audit`, super-coordinator only, reason required) with a
programme action:

- Accept a `programme_id` (and target semester from the selected semester).
- Snapshot before value (academic fields + duration_weeks), apply the helper
  from §7.4, snapshot after value, and insert an audit row with the existing
  reason requirement.
- Apply only to the selected semester's `student_semesters` row. Historical /
  other semester enrollments are not modified; a coordinator who needs to
  correct another semester repeats the correction for that semester.
- Preserve existing error mapping in `server/utils/student-management.ts`;
  surface the "submitted weeks outside new duration" rejection clearly.
- No new RLS write grants are needed: web server calls through its service-role
  path after checking the live super-coordinator role.

### 7.8 Security / RLS summary

- `academic_programmes`: existing authenticated read and coordinator write
  policies; add no anon access. Pre-auth reads go through
  `get_academic_options()`.
- `users`: do not grant students direct update on the academic columns; the
  authenticated column grants remain profile-only. Academic fields are written
  only by the definer RPCs/trigger.
- `student_semesters` / `weekly_logbook_tracking`: students keep select-own and
  their existing logbook submission updates; duration/week creation is done by
  the server helpers. Coordinators continue through server/service-role paths.
- Do **not** revoke the existing authenticated INSERT grant/policies on
  `weekly_logbook_tracking` in this migration. Old mobile clients still call
  that insert to seed 14 rows for an account without a programme; keeping it
  lets old and new clients coexist during rollout. The new mobile app never
  inserts weeks. Revoking client seeding is a separate cleanup after old
  clients are retired.
- Keep helper functions outside exposed schemas and revoke execute from
  public/anon.

### 7.9 Migration, backfill, and rollout

Apply as one recorded migration to the shared live project (repo migration
chains currently drift; do not run `supabase db push` — see the mobile
`supabase/README.md`). Commit the same SQL file to both repos so neither drifts.
The migration:

1. Reconciles/validates `academic_programmes` rows and adds
   `intra_duration_weeks`, then sets `NOT NULL` + check. This step requires the
   catalogue owner's official code/level/active status for the missing
   programmes (including BNS/BCE) before it can run.
2. Replaces `get_academic_options()`, adds the helper, updates
   `complete_academic_profile`, `private.handle_new_user`, and
   `manage_student_record`.
3. Backfills students whose existing programme fields match a catalogue
   programme: set the enrollment duration and top up missing week rows to 18/24
   without touching existing submissions. Backfill updates only enrollments in
   semesters that are currently active or registration-open; closed historical
   semesters are left untouched.
4. Leaves accounts without a matching programme (demo/test accounts with
   "Demo Institute" fields) without a mode until they are reassigned/reset;
   legacy values such as 15 are not valid modes.

Rollout order: apply migration → ship mobile app → ship web dashboard. Until the
new mobile app is widespread, an old app signup without `programme_id` gets a
null duration; the new app's profile gate or the coordinator correction later
sets the duration and tops up rows while preserving any old 14-week rows. An old
client must not be the only source of week seeding once the server seeds rows.

## 8. Mobile app changes

### 8.1 Signup / academic profile

- Fetch active programme options with `get_academic_options()` (pre-auth) and
  let the student choose an institute/programme/level. Display the resulting
  mode, e.g. "24 weeks (ends 16 Aug 2027)" or "18 weeks (ends 5 Jul 2027)",
  computed from the open semester start date.
- Insert an academic programme step in signup. Current signup is 2 steps (About
  You, Security); make it 3 (About You → Programme → Security), updating the
  step indicator and tests.
- Include `programme_id` in `AuthService.signUpStudent` metadata
  (`user_metadata`). The signup trigger then sets the academic profile,
  duration, and weeks atomically.
- Add an **academic profile gate** for already-authenticated students missing
  academic fields/duration (legacy accounts, accounts created without a
  programme, or a future email-confirmation flow). Before showing the normal
  shell/dashboard, show a programme selection screen that calls
  `complete_academic_profile(programmeId)`. After success, refresh the user and
  enrollment and continue. Keep the existing enrollment gate for accounts with
  no `student_semesters` row.

### 8.2 Models and data access

- `User`/user model: read programme fields if needed for profile display.
- `Enrollment`: add `durationWeeks` (from `student_semesters.duration_weeks`)
  and a derived `placementEnd` (`startDate + 7 × durationWeeks`). Update
  `EnrollmentRemoteDataSource.fetchCurrentEnrollment` to select
  `duration_weeks` from `student_semesters` and map it; `get_open_semester()`
  remains the shared open-semester preview.
- `LogbookRemoteDataSource`: remove the `List.generate(14, ...)` seeding path;
  `loadWeeks` should be read-only (reads server-created rows). Do not create
  rows from the client.
- `Journey`: use the student's placement end (derived) rather than the
  semester's overall end for `buildJourney(..., semesterEnd: ...)` so 18-week
  students enter/wrap the "after" chapter on time. Week totals and labels
  should come from the rows/chapter (`WEEK n OF {rows.length}`), not a constant.
  Existing logbook summary/reminder planning already derive from row lists and
  will work with 18/24 rows; verify no `1..14` assumptions remain.
- Profile/INTRA Session display: show programme and duration/mode alongside
  semester dates.

### 8.3 Error states and edge cases

- If programme options fail to load, show a retryable error; do not allow
  signup to submit a programme step without a selection.
- If the server rejects `complete_academic_profile` for an already-set
  programme, show the contact-coordinator message rather than looping.
- If rows are missing unexpectedly, the journey/logbook should surface the
  existing load/error/empty states; do not silently reseed with a guessed
  count.
- Sessions/account switches must not carry academic profile state across users.

## 9. Web dashboard changes

### 9.1 Semester management

- Keep one semester row per intake. The semester form's start date is the
  shared start; display helper text computed from the start date showing the
  18-week and 24-week end dates (using the same formulas), with end date set to
  the overall end (24-week end when both modes run).
- Extend `server/api/semesters.get.ts` (and the `/semesters` UI) to show a
  breakdown of enrolled students by duration (18-week / 24-week / unset), so
  coordinators can see both groups in one semester. No registration/active
  logic changes.

### 9.2 Courses/programmes and Add Student

- Use `academic_programmes` via a coordinator-readable endpoint or the existing
  server supabase client as the source of programme choices.
- Add Student (`server/api/students.post.ts`, `/students` modal) must accept a
  required `programme_id`; validate it is active and pass it in
  `user_metadata.programme_id` when creating the auth user so the signup
  trigger applies the academic profile, duration, and weeks. Remove any client
  assumptions that every student gets a fixed number of weeks.
- Update generated `app/types/supabase.ts` for new columns and function/table
  changes.

### 9.3 Student directory and student profile

- Return programme/institute and `duration_weeks` from `students.get.ts`; add
  programme/mode display and a duration filter (All / 18 weeks / 24 weeks) on
  the directory. Show "Programme not set" where unset.
- Student profile page / `management.get.ts`: show programme and mode/duration;
  ensure logbook weeks shown are `1..N` as generated.
- Super Coordinator's edit panel: expose "Academic details / programme" edit
  using the audited programme action from §7.7, with a required reason and
  before/after history. Keep regular coordinators read-only.

### 9.4 Logbooks, checklists, and dashboard

- `logbooks.get.ts` and `/logbooks` are already row-driven. Add mode/programme
  context (and an optional duration filter) so coordinators can view 18-week
  and 24-week cohorts separately. Do not compute a semester-wide fixed week
  count; weeks 19–24 exist only for 24-week students, and weeks 1–18 align by
  date because both modes share a start.
- `logbooks/summary.get.ts`, reminders, and review queue continue to count
  actual rows; verify 18-week students are not marked overdue after their last
  seeded week. An 18-week student with a missing week 18 remains overdue for
  week 18; they have no week 19+ rows.
- Checklists: `/checklists` templates stay shared; Student Progress keeps
  working. (If the INTRA office later requires different milestone lists by
  mode, add a mode/duration dimension to `checklist_templates` as a follow-up,
  not this change.)
- Dashboard RPC `get_coordinator_dashboard()`: keep its row-based logbook
  metrics (they will reflect the generated rows), add an active-semester
  duration breakdown for the UI (18-week / 24-week / unset), and review
  hard-coded assumptions in the SQL/UI. Because start dates align, the existing
  date-grouped trend remains valid: weeks 1–18 cover both modes, weeks 19–24
  taper to 24-week students. Add tests for an 18-week-only tail and a mixed
  cohort.
- Broadcasts/notifications target roles remain unchanged. PDF exports should
  include the mode/programme where useful.

## 10. Edge cases and failure handling

- **Student lacks programme at signup:** account still exists; profile gate
  asks once. Signup is not blocked by an invalid metadata programme id.
- **Existing 14-week rows:** preserved. Applying 18/24 only appends missing
  weeks; submitted state is never modified.
- **Programme correction 18 → 24:** adds weeks 19–24 (unsubmitted).
- **Programme correction 24 → 18:** deletes unsubmitted weeks 19–24; rejects if
  any of weeks 19–24 is submitted.
- **Programme catalogue correction:** changing a programme's
  `intra_duration_weeks` affects future applications; existing enrollments
  update only through coordinator correction (or an explicit data migration).
- **Demo/UAT accounts:** reset or assign real programmes; do not let 15-week
  demo values drive any UI.
- **No open semester at signup / no enrollment:** academic details may be saved
  without an enrollment; weeks are created when an enrollment exists and the
  programme is applied.

## 11. Verification and acceptance

Database/SQL checks:

- Programme mapping returns 24 for BNS/BCE and 18 for the remaining listed
  programmes; all active programmes have a valid duration before `NOT NULL` is
  enforced.
- Starting 2027-03-01, an 18-week enrollment has rows 1–18 with week 18 ending
  2027-07-05; a 24-week enrollment has rows 1–24 with week 24 ending
  2027-08-16; week 18 aligns in both.
- Top-up preserves submitted flags/timestamps on existing 14-week rows.
- 24 → 18 rejects when a submitted row exists above week 18; otherwise only
  unsubmitted extra rows are removed.
- `get_academic_options()` works as anon and authenticated and includes
  duration; `complete_academic_profile` is blocked for anon and cannot change an
  already-set programme; students cannot update academic fields or enrollment
  duration directly; coordinator action writes an audit row.
- Signup trigger still forces `student` role and only enrolls in an eligible
  registration-open semester.

Mobile checks:

- Signup programme step displays correct duration/end date; metadata includes
  the programme id; new accounts get the right week rows from the server.
- A 24-week student sees 24 weeks and a 24-week end; an 18-week student sees 18
  weeks, enters the after chapter after week 18, and has no week 19+ rows or
  reminders.
- Legacy/missing-programme account sees the academic profile gate; successful
  completion refreshes journey/logbook without stale state.
- Tests that previously assumed 14 weeks are updated; logbook reminders for
  weeks 18 and 24 are covered.

Web checks:

- Only one March 2027 semester; semester cards/API show 18-week vs 24-week
  counts.
- Add Student requires a programme; the new student immediately has programme,
  duration, and generated logbook weeks.
- Student Directory filter by duration returns the correct groups; Student
  Profile shows programme/mode.
- Super Coordinator programme correction requires a reason, writes an audit row,
  and updates weeks per the rules; regular coordinators cannot edit.
- Logbook compliance and dashboard metrics handle a mixed cohort, including the
  week-19+ tail; existing coordinator authorization tests still pass.

## 12. Assumptions and pre-migration data task

- The programme list in the brief is authoritative for mode mapping. The live
  catalogue's existing short names/codes and its missing programmes (notably
  BNS, BCE, BCM, BIOT, BCSS) must be reconciled by the catalogue owner before
  the migration sets `intra_duration_weeks NOT NULL`. Do not guess new codes or
  rename existing rows without that confirmation.
- "Same start day" means the semester `start_date`; no orientation/week-0 shift
  or individual placement-date overrides are in scope.
- Checklist milestones are the same for both modes for now. If 24-week students
  need additional or differently dated milestones, that is a follow-up design
  change to templates and checklist materialization.
- Week 1 ends seven days after `start_date` (the current app convention).
