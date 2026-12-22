# Database

The mobile app reads and writes through Supabase (Postgres + Auth + Storage).
This folder holds the local migration history for the project.

## Current status — read before running `supabase db push`

The repository migration chain does **not** match the project's applied
migration history. Do not run `supabase db push` against the linked project
until the chain is reconciled; it would try to re-apply migrations that have
already run and create duplicate history entries.

Current state (2026-12-17): the live project has **29 applied migrations**
while this folder has **15 SQL files**; 14 web-owned migrations exist only in
the live history and 7 older repo filenames still use different timestamps.
The previously manual migrations `20261121060000_curate_faq_content` and
`20261216090000_harden_signup_role` were verified live and recorded in
`supabase_migrations.schema_migrations`; the three 20261217 hardening
migrations were applied through the migration runner and match the repo.

The live project is the source of truth right now.

### Applied history (`supabase_migrations.schema_migrations` as of 2026-12-17)

| Version | Name | In repo |
|---|---|---|
| 20260706030408 | add_chat_delete_policies | no |
| 20260706090323 | auto_enroll_active_semester | filename differs |
| 20260706093557 | drop_old_cohort_trigger | filename differs |
| 20260706093841 | drop_old_checklist_trigger | filename differs |
| 20261022132151 | coordinator_dashboard_summary | no |
| 20261027023346 | coordinator_student_management | no |
| 20261027085634 | notifications_realtime_replica_identity | filename differs |
| 20261029155835 | broadcast_image_paths | no |
| 20261029164436 | broadcast_fanout | filename differs |
| 20261029170055 | notifications_delete_policy | filename differs |
| 20261029171944 | notifications_archive | filename differs |
| 20261030050243 | super_coordinator_student_management | no |
| 20261030070225 | add_checklist_template_phase_due_date | no |
| 20261104090000 | checklist_phase_due_date | no |
| 20261111053829 | registration_open | yes |
| 20261118141803 | harden_definer_functions | yes |
| 20261118141859 | revoke_anon_dashboard_rpc | yes |
| 20261121043731 | coordinator_dashboard_overview | no |
| 20261121051944 | dashboard_logbook_trend | no |
| 20261121060000 | curate_faq_content | yes |
| 20261122004555 | dashboard_logbook_week_numbers | no |
| 20261122021817 | semester_registration_deadline | no |
| 20261125164921 | student_academic_and_internship_details | no |
| 20261126141020 | academic_programmes | no |
| 20261126141920 | complete_academic_profile | no |
| 20261216090000 | harden_signup_role | yes |
| 20261217003703 | harden_storage_policies_and_buckets | yes |
| 20261217003731 | harden_rls_privileges_and_helpers | yes |
| 20261217003936 | drop_legacy_signup_trigger_stubs | yes |
| 20261222114534 | academic_programme_duration | yes |
| 20261222114654 | apply_programme_to_enrollment | yes |
| 20261222114915 | programme_management_and_dashboard | yes |
| 20261222115006 | normalize_legacy_duration_and_dashboard_counts | yes |
| 20261222120238 | fix_programme_repair_target_and_validation | yes |
| 20261222121448 | allow_legacy_programme_replacement | yes |

## Security changes already applied

**20261118141803 / 20261118141859** — `get_student_dashboard(uuid)`:

- was executable by `anon` and accepted any student id;
- now requires `auth.uid()` (the caller) to be that student or a coordinator;
- pins `search_path = ''`;
- `anon` no longer has `EXECUTE`; `authenticated` keeps it with the guard.

The signup trigger does not use `public.handle_new_user`; it calls
`private.handle_new_user`, which is hardened (`search_path = ''`,
`ON CONFLICT`, registration-open enrollment, forced student role). The unused
public duplicates `public.handle_new_user` and `public.handle_new_auth_user`
were dropped by `20261217003936`.

**20261216090000** hardens the signup trigger so self-registration always
creates a `student` and never copies a client-supplied role.

**20261217003703 / 20261217003731 / 20261217003936**:

- `student-documents` bucket enforces 5 MB and a common document/image MIME
  list; `broadcast-media` uploads/deletes require coordinator/super_coordinator
  roles and owner folder (or super coordinator) rules; coordinator document
  viewing includes super coordinators.
- Client INSERT policies on `public.users` only permit inserting one's own
  `student` row; `notifications` UPDATE grants for `authenticated` are limited
  to `is_read` and `archived_at`, and `anon` write grants were removed.
- `is_coordinator()` includes `super_coordinator` and pins `search_path`;
  `get_open_semester()` applies the signup trigger's end-date rule;
  students/anon only read published FAQs.
- Legacy duplicate signup trigger stubs were dropped.

Remaining auth/domain hardening still needs web-repo coordination: coordinator
accounts use a non-student domain, so email-domain enforcement needs a trusted
server-created marker from the dashboard before a signup rejection trigger can
be applied.

## Baseline a new environment (recommended)

Requires the Supabase CLI, Docker (used by `db dump`), and the project's
database password. The baseline snapshot has **not** been captured yet.

```bash
supabase login
supabase link --project-ref <project-ref>

# 1. Schema snapshot (public schema only)
supabase db dump --schema public -f supabase/baseline/0001_public_schema.sql

# 2. Seed data worth keeping (reference tables only)
supabase db dump --data-only \
  -t public.faqs -t public.faq_categories -t public.checklist_templates \
  -f supabase/baseline/0002_seed.sql
```

The `storage` schema is managed by Supabase — do not dump it wholesale.
Capture the app-owned objects separately:

```sql
-- Storage buckets
select id, name, public, file_size_limit, allowed_mime_types from storage.buckets;

-- RLS policies on storage.objects
select policyname, cmd, roles, qual, with_check
from pg_policies where schemaname = 'storage' order by policyname;
```

Recreate the buckets in the new project and paste the policies into
`0003_storage.sql`.

## Reconcile the migration chain

After the baseline exists, treat it as the new root and retire the old chain:

```bash
mkdir -p supabase/legacy_migrations
git mv supabase/migrations/2026*.sql supabase/legacy_migrations/

git mv supabase/baseline/0001_public_schema.sql \
  supabase/migrations/20261118000000_baseline.sql
```

Then record the baseline and the old versions as applied on **existing**
projects so the CLI stops treating them as pending:

```bash
supabase migration repair --status applied 20261118000000
supabase migration repair --status applied 20260706030408
# ... one per version in the table above
```

On a **new** project, apply only the baseline and the new migrations; the
historical versions are already contained in the baseline.

## Password recovery email template

Password recovery in the mobile app uses Supabase Auth's recovery OTP with
`verifyOTP(type: recovery)`. The project's **Reset Password** email template
(Dashboard → Authentication → Email Templates → Reset Password) must show the
6-digit `{{ .Token }}` code and no reset link. The template lives at
`supabase/templates/recovery.html`:

```html
<h2>Reset Your Password</h2>
<p>Your INTRA Buddy password reset code is:</p>
<p style="font-size: 28px; font-weight: 700; letter-spacing: 6px;">{{ .Token }}</p>
<p>Enter this code in the INTRA Buddy app to choose a new password. It expires in 1 hour.</p>
<p>If you didn't request a password reset, you can ignore this email.</p>
```

- Email OTP length must be **6** (the app validates 6 digits). The live
  project had `otp_length = 8` and the default link template; on 2026-12-21
  both were corrected via the Management API (OTP length 6, subject
  `Your INTRA Buddy password reset code`, body above).
- Delivery uses the project mailer; production deliverability depends on the
  production SMTP setup tracked in `todolist.md` #1.
- A fresh environment needs the same template and `otp_length = 6` applied
  after Auth is configured.
- The web dashboard's login page currently has a placeholder "Forgot
  password?" button with no handler, so the code-only template does not break
  web reset. Its Auth Site URL is still `http://localhost:3000`; if the web app
  later adds link-based recovery, re-add `{{ .ConfirmationURL }}` to this
  template and configure a real Site URL / redirect allowlist.

## Verification

```bash
# Security and performance advisories
# (Dashboard → Advisors, or via the MCP/API)

# RLS must be on for every table
select c.relname, c.relrowsecurity
from pg_class c join pg_namespace n on n.oid = c.relnamespace
where n.nspname = 'public' and c.relkind = 'r'
order by 1;
```

### Known advisories (2026-11-18)

| Advisory | Detail | Action |
|---|---|---|
| `rls_enabled_no_policy` | `coordinator_student_assignments`, `student_management_audit` have RLS with no policies (deny-all) | Decide with the web dashboard: policies, or service-role only |
| `extension_in_public` | `vector` installed in `public` | Move to a dedicated schema when convenient |
| `anon_security_definer_function_executable` | Remaining entries are trigger functions (not callable through PostgREST), `get_open_semester` (needed before signup) and `is_coordinator` (no arguments) | No action; consider dropping the unused `handle_new_*` duplicates |
| `auth_leaked_password_protection` | HaveIBeenPwned check disabled | Enable in Authentication → Providers → Email |
