# Session Handoff

Snapshot of the project state so a new session can start without re-reading the whole history.

## Snapshot

| | |
|---|---|
| Repo | `intra_buddy_mobile_v2` (student-facing Flutter app) |
| Branch | `main` |
| Latest work | Post-UAT hardening (auth error mapping, package-metadata app version, account isolation, chatbot/session fixes, profile blank-name fix, UTC writes/local date rendering, zero-row verification, optimistic-update sequencing, reminders, offline sign-out cleanup, timeout/realtime hardening) plus live DB hardening (storage policies/bucket limits, users insert policies, notifications update grants, coordinator/open-semester/FAQ policies, removed legacy auth trigger stubs, migration history recordings) |
| Version | `1.0.0+1` |
| Flutter / Dart | 3.47.8 / 3.13.7 |
| Xcode | 27.1 (iOS minimum 15.0, Swift Package Manager) — iOS not exercised for UAT |
| Verification | 423 tests passing, analyzer clean, debug APK builds (release signing still pending) |
| Test device | Android phone (`0N14729V221010F4`), release APK sideloaded |

## Changes since the previous snapshot

- **Pre-UAT fix pass** — every S2 and S3/S4 finding from the self-test is fixed:
  - offline requests time out after 10 s and every screen has an explicit error + Try again;
  - new accounts get their 14 logbook weeks seeded from the journey load;
  - user-scoped screen state resets on account switch (shell keyed by user id);
  - archived notifications are reachable and restoreable, with Undo after a swipe;
  - chatbot matching ignores filler/generic keywords and unpublished the stray FAQ;
  - documents have pull-to-refresh; unread notifications are tinted and labelled;
  - late logbook submissions are labelled; "All weeks" renamed "Other weeks";
  - app is portrait-locked; completed milestones read "Was due …"; validation copy names the field.
- **Notifications** — new `ArchivedNotificationsScreen`, `loadArchivedNotifications()` / `restoreNotification()` in the datasource/repository, and `undoArchive` on the controller.
- **Docs/data** — `supabase/migrations/20261121060000_curate_faq_content.sql` records the FAQ keyword/unpublish change; this handoff and `docs/CONTEXT.md` refreshed.

## Completed features

- **Auth** — 3-step signup, `@s.unikl.edu.my` validation, specific error messages, stable single-instance router, session guard. (Email confirmation is currently disabled on the project — see Database.)
- **Journey (home)** — chaptered trail of preparation milestones and the 14 logbook weeks, next-task card, streak copy, celebration overlay with chime/haptics.
- **Enrollment gate** — resolves the student's current semester through `EnrollmentRepository`; shows a pending screen when none exists.
- **Checklist** — batched fetch + batch insert (no N+1), optimistic toggle; its UI is the journey trail.
- **Jobs** — CRUD, statuses, notes, awaited saves with user-visible errors.
- **Documents** — in-app PDF/image preview (`pdfx`), download via system picker, rename, delete, gallery compression, RLS storage key, pull-to-refresh.
- **Logbook** — date-aware states (current / due soon / overdue / upcoming / submitted late), future weeks locked, confirmation + undo, rollback on failure.
- **Local reminders** — 09:00 the day before each unsubmitted due date; tap opens Logbook (including cold start); rescheduled when the journey or logbook loads.
- **Notifications** — personal messages plus coordinator broadcasts fanned out by DB triggers (with images); unread badge and styling; realtime; archive list with restore and swipe Undo.
- **Chatbot** — rule-based FAQ matching with a short thinking/streaming flow, session drawer and example prompts.
- **Profile / Settings** — name and phone editing; version, celebration sound toggle, sign out, debug-only notification test.

## Identity

- App name: **INTRA Buddy** (Android label + iOS display name), version `1.0.0+1`.
- Launcher icon: blue/teal "B" tile with adaptive layers; splash uses the speech-bubble mark.
- In-app mark: `BrandMark` (`assets/branding/intra_buddy_mark.png`) on auth screens and the chat empty state.
- Bottom dock: 4 tabs, route icons, labels at 10.5px with `FittedBox` scaling for large accessibility text.
- Portrait only (Dart `setPreferredOrientations` + `android:screenOrientation`).

## Database

- Migrations in `supabase/migrations/` (**11 files**). The live project's applied history (**17 versions**) still does not match the repo, so **do not run `supabase db push`** until a baseline is adopted — status, commands and the repair plan are in `supabase/README.md`.
- Security applied 2026-11-18: `get_student_dashboard` guard + `search_path` pinning; `anon` grant revoked. The signup trigger uses the already-hardened `private.handle_new_user`.
- **UAT data (21 Nov 2026):**
  - Semester **id 14 `UAT Test Semester 2026`**, 9 Nov 2026 – 15 Feb 2027, `registration_open = true`; new accounts are auto-enrolled and get 14 weeks seeded on first load.
  - 10 checklist templates (4 before / 3 during / 3 after); **13 published FAQs** of 14 rows.
  - **Email confirmation is disabled** on the project: signup returns a confirmed session, no mail is sent, and the app drops straight to the Journey. Testers create fake `uat.<tester>.<ddmm>@s.unikl.edu.my` addresses. Turn confirmation on (and require real inboxes) before any production rollout.
  - `uatone@s.unikl.edu.my` — week 1 submitted late (due 16 Nov, submitted 21 Nov), week 2 current/unsubmitted, 4 archived notifications + an unread "UAT check-in".
  - `uattwo@s.unikl.edu.my` — fresh account with 14 weeks and 10 incomplete checklist rows.
  - Local reminder verified for 22 Nov 2026 09:00; weekly alarms through 14 Feb.
- **Demo data (19 Nov 2026):** semester `INTRA Session 1 2026/2027` (1 Nov 2026 – 7 Feb 2027, active, registration closed), account `hazieq.azrul@s.unikl.edu.my`, 10 checklist items (4 done), 4 jobs, 2 documents.
- Backups `_demo_backup_semesters_20261029` / `_demo_backup_weeks_20261029` can be dropped when no longer needed.

## Where things live

- `docs/CONTEXT.md` — architecture, routing, schema, feature deep dives, theme, known issues.
- `docs/uat/` — session briefing, 21-task test script, bug-report form, install guide and CSV bug log.
- `supabase/README.md` — database status, baseline procedure, remaining advisories.
- `lib/src/app/` — router, theme, shared shell widgets (`BuddyTopBar`, `BuddyDock`, `BrandMark`).
- `lib/src/core/` — auth service, errors, logger, timeout client, shared providers.
- `lib/src/features/` — auth, enrollment, dashboard (shell), journey, checklist, jobs, my_documents, logbook, notifications, chatbot, profile, settings.
- `test/src/` mirrors `lib/`.

## Known limits / next steps

1. **No remote push.** Android FCM is deferred; iOS push needs a paid Apple Developer account.
2. **Reminders** reschedule only when the journey/logbook loads.
3. **Providers are not autoDispose**; user-scoped providers reload on auth changes.
4. **Release APK is debug-signed** (sideloading only).
5. **No integration/E2E tests**; the suite is 423 unit/widget tests.
6. **Document size is not shown** — no `file_size` column; deferred.
7. **Database baseline pending** (live has 29 applied migrations vs 15 repo files; Docker/DB-password dump not run yet); two tables (`coordinator_student_assignments`, `student_management_audit`) have RLS with no policies; leaked-password protection is disabled; server-side email-domain enforcement still needs web-dashboard coordination.
8. **`.env` ships as a Flutter asset** — it must only ever hold the publishable key.
9. **iOS is out of scope** for the current UAT round.

## UAT checklist

- Kit is in `docs/uat/`: briefing, test script (`02`), bug form (`03`), install guide (`04`) and `bug-log.csv`.
- Install `build/app/outputs/flutter-apk/INTRABuddy-1.0.0.apk` (`adb install -r`), uninstall the old build first if the launcher icon looks stale.
- Testers create their own **fake** accounts (`uat.<tester>.<ddmm>@s.unikl.edu.my`) while `registration_open = true`; no email inbox is needed because confirmation is off. `uatone` / `uattwo` are facilitator reference accounts.
- Keep at least one unread notification so the badge, unread styling and "Mark all read" are visible.
- Run the offline check with airplane mode: every screen must fail in ~10 s with Try again, not hang.
- Trigger the local reminder: keep week 2 unsubmitted until 09:00 on 22 Nov (or schedule a week ending soon).
- After UAT: set `registration_open = false` on semester 14; decide whether to keep or archive the UAT accounts.
- The "test notification" action is `kDebugMode`-only; it is absent from a release build.
- Open the app the morning of the session in case the free-tier Supabase project paused.

## Conventions

- Logic changes start with tests; verify with `flutter test`, `flutter analyze`, and `flutter build apk --release`.
- Conventional commits, one logical change each.
- `docs/CONTEXT.md` is the source of truth; update it with meaningful behaviour changes.
