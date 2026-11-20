# Tester Install Guide

INTRA Buddy is **not on the Play Store** for this round. You install the APK
file directly. It takes about two minutes.

## What you need

- An Android phone running **Android 7.0 or newer**.
- About **150 MB** free space (the APK is ~63 MB).
- An unused **`@s.unikl.edu.my`** address for signup. A fake one is fine
  (`uat.t1.2211@s.unikl.edu.my`) — email verification is disabled for UAT, so
  you don't need a real inbox.
- The file `INTRABuddy-1.0.0.apk` from the facilitator.

## Install from a file (most testers)

1. Save the APK somewhere easy to find — **Downloads** or **Files**.
   If it arrived through a chat app, download it first; don't install from the
   chat preview.
2. Open **Files** (or **My Files**) → **Downloads** → tap `INTRABuddy-1.0.0.apk`.
3. Android asks to allow installs from this app:
   - Tap **Settings** on the prompt → enable **Allow from this source** →
     go back.
4. Tap **Install** → **Open**.
5. If Play Protect says the app is unknown, choose **Install anyway** /
   **More details → Install anyway**. This is expected for sideloaded builds.

## Install with a cable (facilitators)

```bash
# From the repo root, with the phone connected and USB debugging on
adb install -r build/app/outputs/flutter-apk/INTRABuddy-1.0.0.apk
```

`-r` keeps existing data. If you see `INSTALL_FAILED_UPDATE_INCOMPATIBLE`, the
old build was signed differently:

```bash
adb uninstall com.example.intra_buddy_mobile_v2
adb install build/app/outputs/flutter-apk/INTRABuddy-1.0.0.apk
```

## First launch

1. Open **INTRA Buddy**.
2. Allow **notifications** when asked — this is how logbook reminders reach
   you. The rest of the app works without it.
3. Tap **Create account** and follow the two steps. Use a fake but unused
   `@s.unikl.edu.my` address (e.g. `uat.t1.2211@s.unikl.edu.my`). Email
   verification is disabled for UAT, so no confirmation mail is sent.
4. Signing up takes you straight to the **Journey** — there is no email step.
5. Check **Profile → Settings**: the version must read **1.0.0+1**.

## Troubleshooting

| Symptom | What to do |
|---|---|
| “App not installed” / “Package appears to be invalid” | Uninstall any older INTRA Buddy build, then install again. |
| “Blocked by Play Protect” | **More details → Install anyway** — the build is debug-signed. |
| Nothing happens when tapping the APK | Enable “Install unknown apps” for the Files app, then retry. |
| Icon still looks like the old app | Uninstall first; Android caches launcher icons. |
| “An account with this email already exists” on signup | Pick a different fake prefix (`uat.t2.2211@…`). |
| “Failed to connect” on first sign-in | Check your connection; requests time out after ~10 seconds by design. |
| Reminder test | Reminders fire at **09:00 the day before** an unsubmitted week's due date; they are local to the device. |

## Privacy

- Your UAT account and the data you enter (name, student ID, phone, documents,
  jobs, logbook marks) live on the project's **test database** and are visible
  to the facilitator.
- Use initials if you prefer; you can delete your test documents and jobs
  before the session ends.
- Don't reuse a real password from another service.

## Uninstall after the session

Settings → Apps → **INTRA Buddy** → **Uninstall**. Uninstalling removes the
local session, cached files and scheduled reminders.
