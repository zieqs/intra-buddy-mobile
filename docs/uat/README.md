# UAT Kit — INTRA Buddy (Android)

Everything needed to run a guided usability test of the release build. The
session is designed for **40–50 minutes per tester**, on their own Android
phone, using the sideloaded APK.

## Files

| File | Purpose |
|---|---|
| [`01-session-briefing.md`](01-session-briefing.md) | What to say before testers start |
| [`02-test-script.md`](02-test-script.md) | 21 numbered tasks with expected results |
| [`03-bug-report-form.md`](03-bug-report-form.md) | Fields, severity scale and triage rules |
| [`04-tester-install-guide.md`](04-tester-install-guide.md) | Sideloading the APK and first launch |
| [`bug-log.csv`](bug-log.csv) | Spreadsheet template for the bug list |

## Facilitator checklist

**Before the session**

- [ ] Build the artifact: `flutter build apk --release`, then copy it to `INTRABuddy-1.0.0.apk` (the build output is `build/app/outputs/flutter-apk/app-release.apk`).
- [ ] Install it once on your own phone and smoke-test sign-in, Journey and Notifications.
- [ ] Confirm the Supabase project is awake (open the app or the dashboard; free tier pauses after inactivity).
- [ ] Confirm semester **14 `UAT Test Semester 2026`** still has `registration_open = true` (testers create their own accounts).
- [ ] Confirm email verification stays **disabled** for UAT (testers use fake addresses). Credentials for the shared accounts are **not** written in this kit.
- [ ] Pick a per-tester address scheme, e.g. `uat.<tester>.<ddmm>@s.unikl.edu.my`.
- [ ] Send the APK and `04-tester-install-guide.md` to testers ahead of time.
- [ ] Prepare a shared folder (Drive/OneDrive) for screenshots and the filled `bug-log.csv`.

**During the session**

- [ ] Assign each tester an ID (`T1`, `T2`, …) so bug reports can be de-duplicated.
- [ ] Send one notification to each tester after they sign up (Dashboard → notifications insert, or the web broadcast tool) so the notification tasks have data.
- [ ] Keep a timer: if a tester is stuck for more than 2 minutes, note it and move on.
- [ ] Capture a screen recording on at least one device.

**After the session**

- [ ] Set `registration_open = false` on semester 14.
- [ ] Triage every row in `bug-log.csv` (S1–S4) and merge duplicates.
- [ ] Decide what blocks the demo vs what becomes known issues in `docs/CONTEXT.md`.

## Scope

**In scope:** account creation and sign-in, journey and milestones, logbook,
jobs, documents, notifications (including archive/restore/Undo), chatbot,
profile, settings, offline behaviour, rotation, large text.

**Out of scope for this round:** iOS, push notifications (FCM), the coordinator
web dashboard, email delivery (confirmation is off), and visual design
sign-off.
