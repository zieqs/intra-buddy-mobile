# INTRA Buddy Promo Video

Vertical 9:16 promo video for INTRA Buddy (FYP), built programmatically with free tooling:
real app screens inside a 3D phone mockup, brand motion graphics, a generated 120 BPM
track, rendered frame-by-frame with Playwright + FFmpeg.

**Output:** [`out/intra-buddy-promo-9x16.mp4`](out/intra-buddy-promo-9x16.mp4) — 1080×1920,
30 fps, 42.0 s, H.264 + AAC. Poster: `out/poster.png`. Contact sheet:
`out/contact-sheet.png`.

## Storyboard

| Time | Scene | Caption |
|---|---|---|
| 0–6 s | Hook — scattered internship cards floating on navy | "Internship admin is a lot." |
| 6–12 s | Reveal — app icon pops in over a blue/teal bloom | "Meet INTRA Buddy" / "Your INTRA companion" |
| 12–18 s | Journey — 3D-tilted phone, real Journey screen, "Next task" callout | "Your whole INTRA journey — one trail." |
| 18–28 s | Logbook — "Tracking only" callout around the portal note, tap "Mark submitted", celebration + confetti burst at 20 s | "Track your logbook. Don't rewrite it." / "Submit on the UniKL portal — mark it done here." |
| 28–36 s | Montage — Jobs, Docs, Alerts, Ask Buddy (2 s cuts) | "Jobs / Docs / Alerts / Ask Buddy" + sub-lines |
| 36–42 s | End card — logo mark, title, tagline, FYP/UniKL line; fades to navy | "Every step, on track." |

Scene cuts land on 2-second bars of the 120 BPM track. The Logbook scene makes
clear that INTRA Buddy only **tracks** the weekly logbook: the in-phone callout
frames the app's own note ("Submit the logbook through the INTRA portal first, then
mark it here.") with a "Tracking only" pill, and the caption states it in words.

## How to re-render

Prerequisites: Node 20+, FFmpeg (with libx264 + aac), Python 3 + numpy + Pillow.

```bash
cd promo
npm install                      # Playwright
npx playwright install chromium  # one-time browser download
npm run render                   # 1260 frames (42 s @ 30 fps) → out/intra-buddy-promo-9x16.mp4
```

Render stills at any timestamp (comma-separated seconds):

```bash
node tools/render.mjs --stills 0.5,2,5,9.8,14.2,26.5   # → out/stills/still-<t>.png
```

Every frame is a pure function of time: `src/main.js` exposes
`window.__promo.renderAt(t)` (no CSS animations/transitions), and the renderer waits for
`window.__promo.ready` (fonts loaded + images decoded) before capturing.

## Source layout

```
promo/
  src/
    index.html, styles.css   stage markup + brand/phone/scene styling
    timeline.js              scenes, montage cuts, easings, frame math (unit-tested)
    main.js                  deterministic renderAt(t) for every scene
    confetti.js              seeded canvas confetti burst at 20.0 s
    assets/
      branding/              icon + mark copied from repo assets/branding
      fonts/                 Fredoka + Nunito copied from repo assets/fonts
      screens/               real app screenshots (1080×2134, status bar cropped)
      audio/promo-beat.wav   generated 42 s track (+ LICENSE.md)
  tools/
    render.mjs               Playwright stills/frames + FFmpeg encode
    make_music.py            numpy synth for promo-beat.wav
    make_seed_docs.py        Pillow PDFs for the promo student's document wallet
  data/
    seed.sql                 idempotent seed for the promo student only
    cleanup.sql              removes all promo rows + storage rows + auth user
  test/timeline.test.mjs     node:test suite (npm test)
```

## Assets and licenses

- **Fonts / branding:** Fredoka and Nunito from the app repo (`assets/fonts`, OFL
  licenses there); icon/mark from `assets/branding`.
- **Screens:** captured from the real app on the Android emulator for the fictional
  promo student **Nur Aisya binti Rahman** (`promo.aisya@s.unikl.edu.my`, programme BSE,
  semester `INTRA Session 1 2026/2027`). All names, companies, notifications and
  documents shown are fictional seed data.
- **Music:** `src/audio/promo-beat.wav` is synthesized by `tools/make_music.py` — no
  third-party samples (see `src/audio/LICENSE.md`).
- No paid tools, stock assets, templates, or watermarks.

## Seed data (live Supabase project)

The promo student was created once through the Supabase Auth REST API + the
`complete_academic_profile` RPC, then seeded with `data/seed.sql`:
4 job applications, 5 notifications (3 unread), 3 uploaded PDFs, weeks 1–8 submitted /
week 9 current & unsubmitted, and 6 completed past-due checklist items. The account
password lives only in the git-ignored `promo/.local/account.txt`.

- **Re-seed (idempotent, touches only this user):** run `data/seed.sql` via the
  Supabase SQL editor / MCP. If the account is ever recreated, re-upload the three PDFs
  first and update the paths in `seed.sql`.
- **Remove the promo account when no longer needed:**
  1. Remove the promo student's folder `<user_id>/` (3 PDFs) in the `student-documents`
     bucket via the Storage dashboard or the Storage API — Supabase blocks direct SQL
     deletes on `storage.objects`, so `cleanup.sql` cannot do this step.
  2. Run `data/cleanup.sql` (deletes the promo user's rows, logbook reviews,
     coordinator assignments, chat sessions, and auth user). Not run yet.
  `public.student_management_audit` is append-only (DB trigger) and cannot be deleted
  from; the promo account has never been managed via the coordinator dashboard, so it
  has no audit rows.
- After tapping "Mark submitted" during capture, reset the current week with the
  commented UPDATE at the end of `seed.sql`.

## Reproducing the app-screen captures

The seven PNGs in `src/assets/screens/` (1080×2134) are real app screenshots taken on
the Android emulator for the promo student. To recreate them from scratch:

1. **Create the promo account** (email confirmation must be off on the Supabase
   project). Sign up through the Auth REST API using `SUPABASE_URL` /
   `SUPABASE_ANON_KEY` from `.env`: `POST /auth/v1/signup` with
   `email: promo.aisya@s.unikl.edu.my`, a locally generated password saved only in
   git-ignored `promo/.local/account.txt`, and metadata
   `{"full_name":"Nur Aisya binti Rahman","student_id":"2026110045","phone_number":"012-345 6789","role":"student","programme_id":11}`.
   Then call `POST /rest/v1/rpc/complete_academic_profile` with
   `Authorization: Bearer <access_token>` and body `{"p_programme_id": 11}` — this
   enrolls the student in the open semester (`INTRA Session 1 2026/2027`) and creates
   18 weekly logbook rows.
2. **Generate and upload the wallet PDFs:**
   `python3 promo/tools/make_seed_docs.py` writes three fictional PDFs into
   `promo/.local/docs-src/` (offer letter, resume, insurance letter). Upload each with
   the user's access token via `POST /storage/v1/object/student-documents/<user_id>/<ts>.pdf`
   (`apikey`, `Authorization: Bearer <token>`, `Content-Type: application/pdf`,
   `x-upsert: true`). If the account/user id is recreated, update the three paths in
   `data/seed.sql`.
3. **Seed the rest of the data:** run `data/seed.sql` (via Supabase SQL editor or MCP)
   — 4 job applications, 5 notifications (3 unread), 3 document rows, weeks 1–8
   submitted + week 9 current/unsubmitted, and 6 completed past-due checklist items.
4. **Boot the emulator and install the app:**
   ```bash
   ~/Library/Android/sdk/emulator/emulator -avd Pixel_4 -no-snapshot-save -no-boot-anim &
   ~/Library/Android/sdk/platform-tools/adb wait-for-device   # wait for sys.boot_completed=1
   flutter build apk --debug
   ~/Library/Android/sdk/platform-tools/adb install -r build/app/outputs/flutter-apk/app-debug.apk
   ~/Library/Android/sdk/platform-tools/adb shell am start -n com.zieqs.intrabuddyv2/.MainActivity
   ```
   Sign in with the promo credentials. Drive the UI with
   `adb shell input tap X Y` / `adb shell input text '...'` (spaces as `%s`),
   inspect with `adb exec-out screencap -p > promo/.local/captures/<name>.png`.
5. **Capture these seven screens** (verify each PNG before accepting):
   - `journey` — Journey tab (week 9 of 18, 8-week streak, "Open week 9" next task).
   - `logbook` — Logbook tab, week 9 marked "This week" / unsubmitted, 8 of 18 submitted.
   - `logbook-submitted` — tap "Mark submitted" → "Mark submitted" in the sheet → wait
     for the full-screen "Week 9 done!" celebration overlay with confetti → capture →
     tap "Back to Journey", then reset week 9 to unsubmitted using the UPDATE commented
     at the end of `data/seed.sql`.
   - `jobs` — Jobs tab (4 applications, 1 offer, Interview/Pending/Offer/Rejected).
   - `documents` — avatar → Profile → "My documents" (3 PDFs).
   - `notifications` — bell icon (3 unread tinted items + 2 read).
   - `chat` — Buddy tab → new chat "+" → type
     `How do I submit my weekly logbook?` → send → wait for the streamed answer.
6. **Crop and save:** drop the Android status bar and gesture pill (top 96 px, bottom
   from y=2230) with Pillow so the CSS phone draws its own status bar, and save
   optimized PNGs to `promo/src/assets/screens/<name>.png` (1080×2134):
   ```python
   from PIL import Image
   im = Image.open('promo/.local/captures/journey.png').convert('RGB')  # 1080×2280
   im.crop((0, 96, 1080, 2230)).save('promo/src/assets/screens/journey.png', optimize=True)
   ```

Never commit the promo password, tokens, or `.env`; `promo/.local/` is git-ignored.

## Verification

- `ffprobe` on the output: h264 1080×1920 30 fps, aac 44.1 kHz stereo, duration 42.0 s.
- Audio: mean ≈ −19.8 dB, peak −1.0 dB.
- `cd promo && npm test` covers the timeline math (scene boundaries, montage cuts,
  easings, frame count) and the browser stage readiness (all fonts/images must load;
  an aborted image makes `window.__promo.ready` reject, so the render exits non-zero).
- Stills are deterministic: rendering the same timestamp twice gives identical PNGs.
