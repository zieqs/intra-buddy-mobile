# Bug Report Form

Fill one row per issue in [`bug-log.csv`](bug-log.csv) (or copy this template
into your form tool). Screenshots and screen recordings go in the shared
folder named after the bug ID.

## Fields

| Field | What to write |
|---|---|
| `bug_id` | `UAT-01`, `UAT-02`, … assigned by the facilitator |
| `task_id` | Script task where you found it (`A1`, `F2`, …) or `EXPLORE` |
| `tester_id` | `T1`, `T2`, … |
| `date_time` | When it happened, `YYYY-MM-DD HH:MM` (24 h) |
| `build` | `1.0.0+1` |
| `device` | Model, e.g. `Pixel 7`, `Redmi Note 12` |
| `android` | Android version, e.g. `14` |
| `screen` | Where, e.g. `Logbook`, `Notifications → Archived` |
| `steps` | Numbered actions, one per line |
| `expected` | What the script says should happen |
| `actual` | What happened instead — exact copy of any message |
| `severity` | `S1`–`S4` (below) |
| `frequency` | `Always` / `Sometimes` / `Once` |
| `evidence` | Screenshot or recording filename |
| `notes` | Workarounds, whether it recovered, relevant timing |
| `status` | Leave blank; facilitator sets `Open` / `Fixed` / `Won't fix` |
| `owner` | Leave blank |
| `fix_commit` | Leave blank |

## Severity scale

| Level | Meaning | Examples |
|---|---|---|
| **S1 — Blocker** | Data loss, security/privacy issue, crash, or a core task cannot be completed at all | App crashes on login; uploaded document silently lost; a student can read another student's notifications |
| **S2 — Major** | A promised feature is broken and there is no reasonable workaround | Archive list never updates; signup always fails; logbook submit returns an error |
| **S3 — Minor** | Works with a workaround, or wrong but not blocking | Pull-to-refresh does nothing but reopening fixes it; wrong status label |
| **S4 — Polish** | Cosmetic or copy | Misaligned chip, awkward wording, inconsistent spacing |

When unsure between two levels, pick the higher one and say why in `notes`.

## Good report vs weak report

**Weak:** “Notifications broken.”

**Good:**

```
task_id:   F2
steps:     1. Open Notifications
           2. Swipe an unread item right-to-left
           3. Tap Undo
           4. Open Archived
expected:  Undo returns the item to the inbox and it is not in Archived.
actual:    Item returns to the inbox but also still appears in Archived.
            Reopening Archived does not remove it.
severity:  S3
frequency: Always (3/3)
evidence:  uat-03-undo-duplicate.mp4
```

## Not bugs (expected behaviour)

- No **push** notifications; reminders are local and only fire when due.
- The app staying in **portrait**.
- Release builds have no “Send test notification”.
- **No confirmation email** is sent; signup finishes with the account already
  verified and drops you on the Journey. That is deliberate for UAT.
- The “FYP 1” question no longer gets an FAQ answer (unpublished on purpose).
- Offline requests fail after about 10 seconds — report if it takes much
  longer, hangs forever, or shows a blank page.
