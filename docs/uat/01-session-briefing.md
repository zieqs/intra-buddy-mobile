# Session Briefing — read to testers before they start

**Time:** ~2 minutes · **Audience:** testers, not developers

---

INTRA Buddy is a student-facing app for the INTRA internship. It tracks your
14-week logbook, the preparation milestones before and after placement, job
applications, documents, notifications from the INTRA office, and a small FAQ
assistant called Buddy.

We are testing the **release build on Android**. You are not testing your own
abilities — if something is confusing, slow or broken, that is useful data.

**How to work**

- Follow the task sheet in order; each task shows what should happen.
- **Think aloud**: say what you expect before you tap.
- Try the obvious wrong thing too (empty fields, back button, rotating the
  phone). Real students will.
- If something fails, keep going if you can, and log it at the end. Don't
  retry more than twice.
- Take a screenshot for anything visual, and note the time — it helps match
  server logs.

**What we are evaluating**

1. Can a new student get from sign-up to a working Journey without help?
2. Are the logbook states and actions understandable?
3. Do notifications behave the way the labels promise (archive is not delete)?
4. Does the app fail gracefully on bad Wi-Fi?
5. Anything that would embarrass us in front of a supervisor.

**Ground rules**

- Create the account with a fake address that ends in `@s.unikl.edu.my` and is
  unique to you, e.g. `uat.t1.2211@s.unikl.edu.my`. **Email verification is
  disabled for UAT**, so you do not need access to that inbox.
- Data you enter is stored on our test database and may be visible to the
  facilitator. Use initials if you prefer.
- Please don't uninstall the app mid-session; if you must, tell the
  facilitator.
- The app is **portrait only** — that is intentional.
- There is **no push notification** service yet; reminders are local to the
  device.

**Known and intentional**

- Signup accepts any unused `@s.unikl.edu.my` address because email
  confirmation is off on the test project. Production will require a real
  inbox.
- The app is not on the Play Store; the install prompt is expected.
- A logbook week is marked **submitted** by you after uploading it through
  the INTRA portal — the app does not upload it.
- “Test notification” in Settings is absent in release builds.

Thank you — the bug log is more valuable than a perfect run.
