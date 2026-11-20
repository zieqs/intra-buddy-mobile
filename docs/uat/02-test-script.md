# Test Script — INTRA Buddy release build

**Tester:** __________  **ID:** ______  **Date:** __________
**Device / Android version:** ______________________________
**Build:** `1.0.0+1` (sideloaded release APK)

Work top to bottom. For each task write **P** (pass), **F** (fail) or **B**
(blocked) and the bug ID. If a task has several checks, tick them in the notes.
Don't spend more than 2 minutes on one step — log it and move on.

---

## A. Install and account

### A1 — Create a new account

Email verification is **turned off** on the test project, so use a fake address
that is unique to you: `uat.<tester>.<ddmm>@s.unikl.edu.my`
(for example `uat.t1.2211@s.unikl.edu.my`). No inbox is needed.

1. Open the app (fresh install). Tap **Create account** / **Sign up**.
2. Step 1: leave everything empty and tap **NEXT**.
3. Enter a full name, any 11-digit student ID, your fake `@s.unikl.edu.my`
   address and a 9–12 digit phone number. Tap **NEXT**.
4. Step 2: enter a password shorter than 6 characters, then a mismatched
   confirmation.
5. Enter a valid password (6+ chars) twice and submit.

**Should see:** field-level messages on step 1; “Password must be at least 6
characters”; “Passwords do not match”; then the app goes **straight to the
Journey** — no confirmation email, because verification is disabled.

**Check:** the account reaches the Journey with its 14 weeks (task A2). If the
address says it is already registered, pick a different prefix.

`Result: ____  Bug: ______`

> Facilitator: do **not** enable “Confirm email” for this UAT round — testers
> do not have real inboxes for these addresses. Production must turn it on.

### A2 — First load on a brand-new account

After the first successful sign-in, do **not** open Logbook yet.

1. Look at **Journey**.
2. Count the week nodes.
3. Switch tabs and come back.

**Should see:** the trail already contains **14 week nodes** plus milestones;
Week 1 is done/missed by date, the current week is highlighted. Nothing is
blank and no screen requires visiting Logbook first.

`Result: ____  Bug: ______`

### A3 — Sign out and back in

1. **Profile → Settings → Sign out**, confirm.
2. Sign back in with the same account.

**Should see:** the login screen, then the same Journey/logbook/jobs data.
No crash, no leftover data from another account.

`Result: ____  Bug: ______`

---

## B. Journey and milestones

### B1 — Read the trail

1. On **Journey**, review the chapter headings and the next-task card.
2. Tap a milestone.

**Should see:** preparation / during / after chapters, a single clear
next action, and a sheet with the milestone title, due date and description.

`Result: ____  Bug: ______`

### B2 — Complete and undo a milestone

1. Open an upcoming milestone that is **not locked**.
2. Tap **Mark done**, confirm.
3. Watch the celebration, then undo it from the sheet.

**Should see:** confirmation dialog, celebration overlay (headline, streak),
the node turns done, then returns to its previous state after undo. No
duplicate rows after undoing and redoing.

`Result: ____  Bug: ______`

### B3 — Completed milestone wording

1. Open a milestone that is **already done** and whose due date is in the past.

**Should see:** “Done” state and the date written as **“Was due 4 Nov”** —
not “Overdue”.

`Result: ____  Bug: ______`

### B4 — Locked milestone

1. Find a milestone that is locked (after-placement chapter).

**Should see:** “This milestone opens later in the internship.” and no way to
mark it done.

`Result: ____  Bug: ______`

---

## C. Logbook

### C1 — Late submission

Week 1's due date has passed on the UAT semester.

1. Open **Logbook**.
2. Find **Week 1** under **OTHER WEEKS**.
3. Mark it submitted, confirm.
4. Undo it.

**Should see:** the section is titled **OTHER WEEKS**; after marking, Week 1
reads **“Submitted late”** and the submitted count increases; undo reverts both.

`Result: ____  Bug: ______`

### C2 — Current week and locking

1. Note the **THIS WEEK** card and its due date.
2. Try to mark a **future** week.

**Should see:** future weeks are tagged **Upcoming** and do nothing when
tapped. The current week can be marked.

`Result: ____  Bug: ______`

### C3 — Pull to refresh

Pull down on the logbook.

**Should see:** the refresh indicator, then the same data (or fresh data if
the facilitator changed something). No full-screen spinner replacing the list.

`Result: ____  Bug: ______`

---

## D. Jobs

### D1 — Validation and add

1. Open **Jobs → +**.
2. Leave **Company name** empty and save.
3. Fill company “Acme Sdn Bhd”, position “Software Intern”, status
   **Pending**, note “UAT”. Save.

**Should see:** **“Enter the company name”** and the sheet stays open; then the
new card with the right status chip and updated counts.

`Result: ____  Bug: ______`

### D2 — Edit, refresh, delete

1. Open the card, change status to **Interview**, edit the note, save.
2. Pull to refresh.
3. Delete it: cancel once, then confirm.

**Should see:** the chip changes to Interview and survives the refresh; cancel
keeps the row; delete removes it and the counts drop.

`Result: ____  Bug: ______`

---

## E. Documents

### E1 — Upload and preview

1. Open **My Documents → + → Choose from Gallery**.
2. Pick an image, name it “UAT image”, upload.
3. On the card, open the **⋮** menu → **Preview**.
4. From the same menu, **Rename** it, then **Download** it once.

**Should see:** upload success SnackBar, the card appears, preview opens in the
app, rename and download both report success.

`Result: ____  Bug: ______`

### E2 — Pull to refresh

1. With at least one document, pull down.
2. Delete every document, then pull down on the empty state.

**Should see:** the list reloads without clearing; the empty state still
responds to the pull gesture. With airplane mode on, the existing list stays
and a “Couldn't refresh documents” SnackBar appears.

`Result: ____  Bug: ______`

---

## F. Notifications

> Facilitator: send one notification to this tester's account before F1, and a
> second one during F3.

### F1 — Unread state and marking read

1. Open **Notifications** (or tap the bell).
2. Look at the new, unread item.
3. Tap it, then use **Mark all read** on another unread item if available.

**Should see:** the unread row has a tinted background, a dot, **New** next to
the time and a heavier title. The bell badge shows the unread count. Tapping
marks it read and the badge drops.

`Result: ____  Bug: ______`

### F2 — Archive, Undo and Restore

1. Swipe a notification **right to left**.
2. Tap **Undo** in the SnackBar.
3. Swipe it again, then open the archive icon in the app bar.
4. Tap **Restore** on it.

**Should see:** “Notification archived” with an **Undo** action; Undo puts it
back in the inbox and the badge returns. The **Archived** screen lists it and
**Restore** moves it back to the inbox. Restoring twice must not duplicate it.

`Result: ____  Bug: ______`

### F3 — Archive read and realtime

1. Tap the overflow menu → **Archive read** → confirm.
2. Immediately open **Archived**.
3. While the screen is open, ask the facilitator to send another notification.

**Should see:** the just-archived read items are listed **without restarting**
the app; the new notification makes the bell badge change without pulling to
refresh.

`Result: ____  Bug: ______`

---

## G. Buddy (chatbot)

### G1 — FAQ answer

1. Open **Buddy**.
2. Ask: “How do I submit my weekly logbook?”
3. Ask: “What's the time now?”

**Should see:** a relevant logbook FAQ answer for the first question. The
second must **not** return the reminder/logbook-reminder answer — it should
fall back to the assistant (“I couldn't find a matching FAQ…” or similar).

`Result: ____  Bug: ______`

### G2 — Streaming, stop and history

1. Send a longer question and tap **Stop** while it is thinking/streaming.
2. Open the session drawer; start a new chat; reopen the old one.

**Should see:** stopping leaves a complete message (not a stuck spinner); the
drawer lists both sessions and reopening restores messages.

`Result: ____  Bug: ______`

---

## H. Profile and settings

### H1 — Profile editing

1. Open the avatar → **Edit**.
2. Clear the full name and save.
3. Enter letters in the phone field and save.
4. Fix both, change the name, save. Then edit again and **Cancel**.

**Should see:** **“Enter your full name”**, **“Enter 9–12 digits”**, then the
saved name appears everywhere and the avatar initial updates. Cancel restores
the previous values.

`Result: ____  Bug: ______`

### H2 — Settings

1. Check the version and the celebration sound toggle.
2. Toggle sound off, close and reopen the app.
3. Sign out from Settings.

**Should see:** version **1.0.0+1**; the toggle keeps its value after restart;
sign out returns to login. “Send test notification” is **absent** (release).

`Result: ____  Bug: ______`

---

## I. Resilience and accessibility

### I1 — Offline

1. Turn on **airplane mode**.
2. Visit Journey, Logbook, Jobs, My Documents, Profile and Buddy.
3. Turn airplane mode off and use **Try again**.

**Should see:** each screen fails within ~10 seconds with an error and a
**Try again** action — never a blank white page or an endless spinner. Retry
works once the network returns.

`Result: ____  Bug: ______`

### I2 — Large text and rotation

1. Set the system font size to the largest value.
2. Visit Journey, Logbook, Notifications and the dock.
3. Rotate the phone.

**Should see:** labels wrap or scale without clipping or overlapping; the app
stays in portrait.

`Result: ____  Bug: ______`

---

## Wrap-up

1. Which task was most confusing, and why?
2. What would you expect “Archive” to do after using it today?
3. Would you trust the app to track your logbook for a real internship? Why?
4. Anything that felt slow?

Hand the completed script and `bug-log.csv` rows to the facilitator.
