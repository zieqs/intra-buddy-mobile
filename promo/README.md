# INTRA Buddy Promo Video

Vertical 9:16 promo video for INTRA Buddy (FYP), built programmatically with free tooling:
real app screens inside a 3D phone mockup, brand motion graphics, a generated 120 BPM
track, rendered frame-by-frame with Playwright + FFmpeg.

**Output:** [`out/intra-buddy-promo-9x16.mp4`](out/intra-buddy-promo-9x16.mp4) — 1080×1920,
30 fps, 28.0 s, H.264 + AAC. Poster: `out/poster.png`. Contact sheet:
`out/contact-sheet.png`.

## Storyboard

| Time | Scene | Caption |
|---|---|---|
| 0–4 s | Hook — scattered internship cards floating on navy | "Internship admin is a lot." |
| 4–8 s | Reveal — app icon pops in over a blue/teal bloom | "Meet INTRA Buddy" / "Your INTRA companion" |
| 8–12 s | Journey — 3D-tilted phone, real Journey screen, "Next task" callout | "Your whole INTRA journey — one trail." |
| 12–18 s | Logbook — tap "Mark submitted", celebration screen + confetti burst | "Weekly logbooks, done in seconds." |
| 18–24 s | Montage — Jobs, Docs, Alerts, Ask Buddy (1.5 s cuts) | "Jobs / Docs / Alerts / Ask Buddy" + sub-lines |
| 24–28 s | End card — logo mark, title, tagline, FYP/UniKL line | "Every step, on track." |

Scene cuts land on 2-second bars of the 120 BPM track.

## How to re-render

Prerequisites: Node 20+, FFmpeg (with libx264 + aac), Python 3 + numpy + Pillow.

```bash
cd promo
npm install                      # Playwright
npx playwright install chromium  # one-time browser download
npm run render                   # 840 frames → out/intra-buddy-promo-9x16.mp4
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
    confetti.js              seeded canvas confetti burst at 14.0 s
    assets/
      branding/              icon + mark copied from repo assets/branding
      fonts/                 Fredoka + Nunito copied from repo assets/fonts
      screens/               real app screenshots (1080×2134, status bar cropped)
      audio/promo-beat.wav   generated 28 s track (+ LICENSE.md)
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
- **Remove the promo account when no longer needed:** run `data/cleanup.sql` (deletes
  the promo user's rows, chat sessions, storage rows, and auth user). Not run yet.
- After tapping "Mark submitted" during capture, reset the current week with the
  commented UPDATE at the end of `seed.sql`.

## Verification

- `ffprobe` on the output: h264 1080×1920 30 fps, aac 44.1 kHz stereo, duration 28.0 s.
- Audio: mean ≈ −19.6 dB, peak −1.0 dB.
- `cd promo && npm test` covers the timeline math (scene boundaries, montage cuts,
  easings, frame count).
- Stills are deterministic: rendering the same timestamp twice gives identical PNGs.
