import { WIDTH, HEIGHT, FPS, DURATION, SCENES, MONTAGE_CUTS, STILL_TIMES, easing, montageAt } from './timeline.js';
import { renderConfetti } from './confetti.js';

const clamp = (x, lo = 0, hi = 1) => Math.min(hi, Math.max(lo, x));
const lerp = (a, b, p) => a + (b - a) * p;
const prog = (t, a, b) => clamp((t - a) / (b - a));
const E = easing;
const $ = (sel, root = document) => root.querySelector(sel);

const sceneEls = Object.fromEntries(
  [...document.querySelectorAll('.scene')].map((el) => [el.dataset.scene, el]),
);

// ---------------------------------------------------------------------------
// Background
// ---------------------------------------------------------------------------
const glowA = $('.glow-a');
const glowB = $('.glow-b');
const glowC = $('.glow-c');

function renderBackground(t) {
  glowB.style.opacity = '1';
  glowC.style.opacity = '1';
  glowA.style.transform = `translate(${Math.sin(t * 0.3) * 40}px, ${Math.cos(t * 0.26) * 36}px) scale(${1 + 0.06 * Math.sin(t * 0.24)})`;
  glowB.style.transform = `translate(${Math.cos(t * 0.26 + 1) * 54}px, ${Math.sin(t * 0.22) * 44}px) scale(${1 + 0.08 * Math.sin(t * 0.2 + 1.2)})`;
  glowC.style.transform = `translate(${Math.sin(t * 0.2 + 2) * 40}px, ${Math.cos(t * 0.19 + 0.5) * 30}px) scale(${1 + 0.07 * Math.sin(t * 0.27 + 2.3)})`;
}

// ---------------------------------------------------------------------------
// Scene visibility (0.24 s crossfades centred on each cut)
// ---------------------------------------------------------------------------
const XFADE = 0.12;

function sceneAlpha(scene, t) {
  if (scene.id === 'hook') {
    return t < scene.end - XFADE ? 1 : 1 - E.easeInOutCubic(prog(t, scene.end - XFADE, scene.end + XFADE));
  }
  if (scene.id === 'endcard') {
    const enter = E.easeOutCubic(prog(t, scene.start - XFADE, scene.start + XFADE));
    const exit = 1 - E.easeInOutCubic(prog(t, DURATION - 0.9, DURATION - 0.05));
    return enter * exit;
  }
  const enter = E.easeOutCubic(prog(t, scene.start - XFADE, scene.start + XFADE));
  const exit = 1 - E.easeInOutCubic(prog(t, scene.end - XFADE, scene.end + XFADE));
  return Math.min(enter, exit);
}

function renderScenes(t) {
  for (const scene of SCENES) {
    const el = sceneEls[scene.id];
    if (!el) continue;
    const alpha = sceneAlpha(scene, t);
    const visible = alpha > 0.001;
    el.style.display = visible ? 'block' : 'none';
    el.style.opacity = String(alpha);
  }
}

// ---------------------------------------------------------------------------
// Hook scene (0-6 s)
// ---------------------------------------------------------------------------
const hookInner = $('#hook-inner');
const hookTitle = $('.hook-title');
const hookCards = [
  { el: $('#hcard-doc'), enterAt: 0.1, fromX: -70, fromY: 30, enterRot: -12, rot: -7, driftY: 13, driftRot: 1.2, period: 6.0, phase: 0.2 },
  { el: $('#hcard-chat'), enterAt: 0.4, fromX: 90, fromY: 24, enterRot: 10, rot: 5, driftY: 15, driftRot: 1.1, period: 6.8, phase: 1.4 },
  { el: $('#hcard-alert'), enterAt: 0.7, fromX: -80, fromY: 30, enterRot: 9, rot: 4, driftY: 12, driftRot: 1.3, period: 6.2, phase: 2.6 },
  { el: $('#hcard-job'), enterAt: 1.0, fromX: 90, fromY: 28, enterRot: -10, rot: -5, driftY: 14, driftRot: 1.1, period: 7.0, phase: 0.9 },
];

function renderHook(t) {
  const local = t;
  if (local > 6.4) return;

  hookInner.style.transform = `scale(${1 + 0.045 * (local / 6)})`;

  for (const c of hookCards) {
    const p = E.easeOutCubic(prog(local, c.enterAt, c.enterAt + 0.75));
    const wobble = Math.sin((local / c.period) * Math.PI * 2 + c.phase);
    const x = lerp(c.fromX, 0, p) + Math.sin((local + c.phase) * 0.8) * 6;
    const y = lerp(c.fromY, 0, p) + wobble * c.driftY;
    const rot = lerp(c.enterRot, c.rot, p) + wobble * c.driftRot;
    const scale = lerp(0.92, 1, p);
    c.el.style.opacity = String(p);
    c.el.style.transform = `translate3d(${x}px, ${y}px, 0) rotate(${rot}deg) scale(${scale})`;
  }

  const tp = E.easeOutCubic(prog(local, 0.1, 0.9));
  hookTitle.style.opacity = '1';
  hookTitle.style.transform = `translate3d(0, ${lerp(40, 0, tp)}px, 0) scale(${lerp(0.94, 1, tp)})`;
}

// ---------------------------------------------------------------------------
// Reveal scene (6-12 s)
// ---------------------------------------------------------------------------
const REVEAL_START = 6;
const revealBloom = $('#reveal-bloom');
const revealRing = $('#reveal-ring');
const revealIconWrap = $('#reveal-icon-wrap');
const revealTitle = $('#reveal-title');
const revealSub = $('#reveal-sub');

function renderReveal(t) {
  const local = t - REVEAL_START;
  if (local < -0.3 || local > 6.4) return;

  const bp = E.easeOutCubic(prog(local, 0, 1.4));
  revealBloom.style.opacity = String(lerp(0.2, 0.95, bp));
  revealBloom.style.transform = `scale(${lerp(0.55, 1.05, bp) + 0.02 * Math.sin(local * 1.2)})`;

  const rp = E.easeOutCubic(prog(local, 0.15, 1.5));
  revealRing.style.opacity = String(0.9 * rp);
  revealRing.style.transform = `scale(${lerp(0.7, 1.0, rp) + 0.03 * Math.sin(local * 1.5)})`;

  const ip = prog(local, 0, 1.0);
  const pop = E.easeOutBack(ip);
  const iconScale = lerp(0.4, 1, pop);
  const iconRot = lerp(-14, 0, E.easeOutCubic(prog(local, 0, 1.1)));
  const floatY = Math.sin(local * 1.3) * 8 * prog(local, 1.1, 1.9);
  revealIconWrap.style.opacity = String(clamp(prog(local, 0, 0.3)));
  revealIconWrap.style.transform = `translate3d(0, ${floatY}px, 0) rotate(${iconRot}deg) scale(${iconScale})`;

  const tp = E.easeOutCubic(prog(local, 0.55, 1.45));
  revealTitle.style.opacity = String(tp);
  revealTitle.style.transform = `translate3d(0, ${lerp(56, 0, tp)}px, 0) scale(${lerp(0.96, 1, tp)})`;

  const sp = E.easeOutCubic(prog(local, 0.9, 1.8));
  revealSub.style.opacity = String(sp);
  revealSub.style.transform = `translate3d(0, ${lerp(40, 0, sp)}px, 0)`;
}

// ---------------------------------------------------------------------------
// Phone mockup + Journey (12-18 s) + Logbook (18-28 s)
// ---------------------------------------------------------------------------
const phonePersp = $('#phone-persp');
const phone = $('#phone');
const phoneHalo = $('#phone-halo');
const motionVideos = Object.fromEntries(
  [...document.querySelectorAll('.screen-video')].map((el) => [el.dataset.motion, el]),
);
const screenImgs = Object.fromEntries(
  [...document.querySelectorAll('.screen-img')].map((el) => [el.dataset.screen, el]),
);
const phoneCallout = $('#phone-callout');
const phoneTrackCallout = $('#phone-track-callout');
const tapDot = $('#tap-dot');
const tapCore = $('.tap-core', tapDot);
const tapRing = $('.tap-ring', tapDot);
const tapSheet = $('#tap-dot-sheet');
const tapSheetCore = $('.tap-core', tapSheet);
const tapSheetRing = $('.tap-ring', tapSheet);
const phoneStatus = $('.phone-status');

// Each edited clip starts at its stage time and runs for its encoded duration.
const MOTION_CLIPS = {
  journey: { start: 13.0, duration: 4.366 },
  logbook: { start: 18.0, duration: 9.966 },
  jobs: { start: 28.0, duration: 1.966 },
  alerts: { start: 32.0, duration: 2.0 },
  buddy: { start: 34.0, duration: 1.966 },
};

const pendingSeeks = [];

function setScreen(name) {
  for (const [key, el] of Object.entries(motionVideos)) {
    el.style.display = key === name ? 'block' : 'none';
  }
  for (const [key, el] of Object.entries(screenImgs)) {
    el.style.display = key === name ? 'block' : 'none';
  }
}

function activeScreen(t) {
  if (t < 18) return 'journey';
  if (t < 28) return 'logbook';
  if (t < 30) return 'jobs';
  if (t < 32) return 'docs';
  if (t < 34) return 'alerts';
  return 'buddy';
}

function renderMotion(t) {
  const name = activeScreen(t);
  const cfg = MOTION_CLIPS[name];
  const video = motionVideos[name];
  if (!cfg || !video) return;
  const vt = Math.max(0, Math.min(t - cfg.start, cfg.duration - 0.02));
  if (Math.abs(video.currentTime - vt) > 0.0005) {
    pendingSeeks.push(
      new Promise((resolve) => {
        const done = () => {
          video.removeEventListener('seeked', done);
          resolve();
        };
        video.addEventListener('seeked', done);
        video.currentTime = vt;
      }),
    );
  }
}

const SUBMIT_TIME = 24.0;

function renderPhone(t) {
  const visible = t >= 11.85 && t <= 36.15;
  phonePersp.style.display = visible ? 'block' : 'none';
  phoneHalo.style.display = visible ? 'block' : 'none';
  if (!visible) return;

  const screen = activeScreen(t);
  setScreen(screen);

  let x = 0;
  let y = 0;
  let rx = 0;
  let ry = 0;
  let rz = 0;
  let scale = 1;
  let opacity = 1;

  phoneCallout.style.opacity = '0';
  phoneTrackCallout.style.opacity = '0';
  tapDot.style.opacity = '0';
  tapSheet.style.opacity = '0';

  if (t < 18) {
    // Journey (12-18 s): rises into a 3D-tilted pose; the recording scrolls the trail.
    const p = E.easeOutCubic(prog(t, 12.0, 13.3));
    const drift = prog(t, 13.3, 13.8);
    ry = lerp(-34, -16, p) + 4 * Math.sin((t - 13.3) * 0.45) * drift;
    rx = lerp(12, 5, p) + 1.2 * Math.sin((t - 13.3) * 0.55 + 1) * drift;
    rz = lerp(-8, -2.5, p) + 1.2 * Math.sin((t - 13.3) * 0.4) * drift;
    y = lerp(190, 0, p) + 8 * Math.sin((t - 13.3) * 0.8) * drift;
    scale = lerp(0.78, 0.95, p) + 0.02 * prog(t, 13.3, 18);
    opacity = clamp(prog(t, 11.88, 12.2));

    // Callout ring over the "Week 9 / Open week 9" card (13.0-14.75 s, before scroll)
    const cp = E.easeOutCubic(prog(t, 13.0, 13.3)) * (1 - E.easeInOutCubic(prog(t, 14.45, 14.75)));
    phoneCallout.style.opacity = String(cp);
    phoneCallout.style.transform = `scale(${1 + 0.015 * Math.sin((t - 13.0) * 5)})`;
  } else if (t < 28) {
    // Logbook (18-28 s): real interaction clip; celebration lands at 24.0 s.
    const q = E.easeOutCubic(prog(t, 18.0, 19.4));
    const drift = prog(t, 19.4, 20.0);
    ry = lerp(-12.6, -3, q) + 1.2 * Math.sin((t - 19.4) * 0.7) * drift;
    rx = lerp(5.9, 1, q);
    rz = lerp(-1.3, 0, q);
    const popWindow = prog(t, SUBMIT_TIME, SUBMIT_TIME + 0.65);
    const pop = t >= SUBMIT_TIME && t < SUBMIT_TIME + 0.65 ? Math.sin(popWindow * Math.PI) : 0;
    y = lerp(-1.3, -20, q) + 3 * Math.sin((t - 19.4) * 1.2) * drift - pop * 16;
    scale = lerp(0.97, 1.0, q) + 0.04 * pop + 0.02 * prog(t, SUBMIT_TIME + 0.6, 28);

    // "Tracking only" callout around the app's own portal note (18.8-22.15 s)
    const tcall = E.easeOutCubic(prog(t, 18.8, 19.15)) * (1 - E.easeInOutCubic(prog(t, 21.9, 22.15)));
    phoneTrackCallout.style.opacity = String(tcall);
    phoneTrackCallout.style.transform = `scale(${1 + 0.012 * Math.sin((t - 18.8) * 5)})`;

    // Tap 1 on "Mark submitted" (around 20.45-20.7 s, as the sheet slides in)
    const t1In = E.easeOutCubic(prog(t, 20.28, 20.45));
    const t1Out = 1 - E.easeInOutCubic(prog(t, 20.72, 20.88));
    tapDot.style.opacity = String(t1In * t1Out);
    const press1 = 1 - 0.18 * Math.sin(prog(t, 20.42, 20.72) * Math.PI);
    tapCore.style.transform = `scale(${press1})`;
    const ring1 = prog(t, 20.55, 20.82);
    tapRing.style.opacity = ring1 > 0 && ring1 < 1 ? String((1 - ring1) * 0.95) : '0';
    tapRing.style.transform = `scale(${lerp(0.55, 2.4, E.easeOutCubic(ring1))})`;

    // Tap 2 on the confirmation sheet's "Mark submitted" (around 22.2 s)
    const t2In = E.easeOutCubic(prog(t, 21.92, 22.05));
    const t2Out = 1 - E.easeInOutCubic(prog(t, 22.18, 22.34));
    tapSheet.style.opacity = String(t2In * t2Out);
    const press2 = 1 - 0.18 * Math.sin(prog(t, 22.08, 22.3) * Math.PI);
    tapSheetCore.style.transform = `scale(${press2})`;
    const ring2 = prog(t, 22.16, 22.4);
    tapSheetRing.style.opacity = ring2 > 0 && ring2 < 1 ? String((1 - ring2) * 0.95) : '0';
    tapSheetRing.style.transform = `scale(${lerp(0.55, 2.4, E.easeOutCubic(ring2))})`;
  } else {
    // Montage camera moves (28-36 s): 2 s per cut.
    const cut = montageAt(t) || MONTAGE_CUTS[MONTAGE_CUTS.length - 1];
    const local = t - cut.start;
    const q = E.easeOutCubic(prog(local, 0, 0.55));
    if (cut.id === 'jobs') {
      ry = lerp(20, -9, q);
      rx = lerp(6, 3, q);
      rz = lerp(4, -2, q);
      x = lerp(120, 0, q);
      y = -8 + 5 * Math.sin(local * 1.5);
      scale = 0.98;
    } else if (cut.id === 'docs') {
      ry = lerp(10, 6, q);
      rx = lerp(-9, 4, q);
      rz = lerp(2, -1, q);
      x = lerp(-60, 0, q);
      y = lerp(30, -18, q);
      scale = 1.01;
    } else if (cut.id === 'alerts') {
      ry = lerp(-12, -5, q);
      rx = 2;
      rz = lerp(5, 0, q);
      x = 0;
      y = -18;
      scale = lerp(0.95, 1.03, E.easeOutBack(prog(local, 0, 0.45)));
    } else {
      ry = 6 + 1.5 * Math.sin(local * 1.2);
      rx = 2;
      rz = 1.5 * Math.sin(local * 1.0);
      x = 0;
      y = -18 + 7 * Math.sin(local * 1.2);
      scale = 1.0;
    }
    opacity = 1 - E.easeInOutCubic(prog(t, 35.88, 36.12));
  }

  phoneStatus.classList.toggle('on-blue', t >= SUBMIT_TIME && t < 28);
  phone.style.opacity = String(opacity);
  phone.style.transform =
    `translate3d(${x}px, ${y}px, 0) rotateX(${rx}deg) rotateY(${ry}deg) rotateZ(${rz}deg) scale(${scale})`;
  phoneHalo.style.opacity = String(0.92 * opacity);
  phoneHalo.style.transform = `scale(${0.92 + 0.06 * Math.sin(t * 0.75)})`;
}

// ---------------------------------------------------------------------------
// Captions for Journey + Logbook
// ---------------------------------------------------------------------------
const captionJourney = $('#caption-journey');
const captionLogbook = $('#caption-logbook');
const captionLogbookSub = $('#caption-logbook-sub');

function renderCaptions(t) {
  {
    const p = E.easeOutCubic(prog(t, 12.6, 13.4));
    const out = 1 - E.easeInOutCubic(prog(t, 17.55, 17.95));
    captionJourney.style.opacity = String(p * out);
    captionJourney.style.transform = `translate3d(0, ${lerp(46, 0, p)}px, 0)`;
  }
  {
    const p = E.easeOutCubic(prog(t, 18.45, 19.25));
    const out = 1 - E.easeInOutCubic(prog(t, 27.45, 27.9));
    captionLogbook.style.opacity = String(Math.min(p, out));
    captionLogbook.style.transform = `translate3d(0, ${lerp(46, 0, p)}px, 0)`;
    const sp = E.easeOutCubic(prog(t, 18.8, 19.6));
    captionLogbookSub.style.opacity = String(sp);
    captionLogbookSub.style.transform = `translate3d(0, ${lerp(28, 0, sp)}px, 0)`;
  }
}

// ---------------------------------------------------------------------------
// Confetti layer (20.0-23.4 s)
// ---------------------------------------------------------------------------
const confettiCanvas = $('#confetti');
const confettiCtx = confettiCanvas.getContext('2d');
let confettiOn = false;

function renderConfettiAt(t) {
  const active = t >= SUBMIT_TIME && t < SUBMIT_TIME + 3.4;
  if (active) {
    confettiCanvas.style.display = 'block';
    renderConfetti(confettiCtx, t, {
      burstTime: SUBMIT_TIME,
      colors: ['#2563EB', '#10BFC0', '#FFC53D', '#FFFFFF', '#60A5FA', '#F4F8FF'],
      width: WIDTH,
      height: HEIGHT,
      originX: 540,
      originY: 790,
    });
    confettiOn = true;
  } else if (confettiOn) {
    confettiCtx.clearRect(0, 0, WIDTH, HEIGHT);
    confettiCanvas.style.display = 'none';
    confettiOn = false;
  }
}

// ---------------------------------------------------------------------------
// Montage labels + cut accents (28-36 s)
// ---------------------------------------------------------------------------
const montageLabels = Object.fromEntries(
  [...document.querySelectorAll('.m-label')].map((el) => [el.dataset.cut, el]),
);
for (const cut of MONTAGE_CUTS) {
  const el = montageLabels[cut.id];
  if (!el) continue;
  $('.m-label-main', el).textContent = cut.label;
  $('.m-label-sub', el).textContent = cut.sub;
}
const cutFlash = $('#cut-flash');

function renderMontage(t) {
  for (const cut of MONTAGE_CUTS) {
    const el = montageLabels[cut.id];
    const active = t >= cut.start && t < cut.end;
    if (!active) {
      el.style.display = 'none';
      continue;
    }
    const local = t - cut.start;
    const pop = E.easeOutBack(clamp(local / 0.5));
    el.style.display = 'block';
    el.style.opacity = String(clamp(local / 0.15));
    el.style.transform = `translate3d(0, ${lerp(30, 0, E.easeOutCubic(clamp(local / 0.4)))}px, 0) scale(${lerp(0.82, 1, pop)})`;
  }

  let flash = 0;
  for (const cut of MONTAGE_CUTS) {
    const local = t - cut.start;
    if (local >= 0 && local < 0.18) flash = Math.max(flash, 1 - local / 0.18);
  }
  cutFlash.style.opacity = String(0.22 * flash);

  const cutIdx = MONTAGE_CUTS.findIndex((c) => t >= c.start && t < c.end);
  if (cutIdx >= 0) {
    const bx = [-130, 170, -70, 150][cutIdx];
    const by = [-40, 130, 90, -20][cutIdx];
    glowB.style.transform = `translate(${bx}px, ${by}px) scale(${1.05 + 0.04 * Math.sin(t * 1.8)})`;
    glowB.style.opacity = String(0.9 + 0.1 * Math.sin(t * 1.5 + cutIdx));
    glowC.style.transform = `translate(${-bx * 0.6}px, ${-by * 0.5}px) scale(1.08)`;
    glowC.style.opacity = String(0.85 + 0.15 * Math.sin(t * 1.2 + 1 + cutIdx));
  }
}

// ---------------------------------------------------------------------------
// End card (36-42 s)
// ---------------------------------------------------------------------------
const ENDCARD_START = 36;
const endcardInner = $('#endcard-inner');
const endcardHalo = $('#endcard-halo');
const endcardMarkWrap = $('#endcard-mark-wrap');
const endcardTitle = $('#endcard-title');
const endcardTagline = $('#endcard-tagline');
const endcardRule = $('#endcard-rule');
const endcardFyp = $('#endcard-fyp');

function renderEndcard(t) {
  const local = t - ENDCARD_START;
  if (local < -0.3) return;

  endcardInner.style.transform = `scale(${1 + 0.018 * clamp(local / 6)})`;

  const haloP = E.easeOutCubic(clamp(local / 1.3));
  endcardHalo.style.opacity = String(lerp(0.2, 1, haloP));
  endcardHalo.style.transform = `scale(${lerp(0.6, 1.05, haloP)})`;

  const mp = E.easeOutBack(clamp(local / 1.0));
  endcardMarkWrap.style.opacity = String(clamp(local / 0.35));
  endcardMarkWrap.style.transform =
    `translate3d(0, ${Math.sin(local * 1.3) * 8 * clamp((local - 1.0) / 0.7)}px, 0) rotate(${lerp(-8, 0, E.easeOutCubic(clamp(local / 1.0)))}deg) scale(${lerp(0.4, 1, mp)})`;

  const tp = E.easeOutCubic(clamp((local - 0.55) / 0.9));
  endcardTitle.style.opacity = String(tp);
  endcardTitle.style.transform = `translate3d(0, ${lerp(60, 0, tp)}px, 0) scale(${lerp(0.96, 1, tp)})`;

  const gp = E.easeOutCubic(clamp((local - 0.85) / 0.9));
  endcardTagline.style.opacity = String(gp);
  endcardTagline.style.transform = `translate3d(0, ${lerp(40, 0, gp)}px, 0)`;

  const rp = E.easeOutCubic(clamp((local - 1.05) / 0.65));
  endcardRule.style.opacity = String(rp);
  endcardRule.style.transform = `scaleX(${lerp(0.2, 1, rp)})`;

  const fp = E.easeOutCubic(clamp((local - 1.2) / 0.75));
  endcardFyp.style.opacity = String(fp);
  endcardFyp.style.transform = `translate3d(0, ${lerp(24, 0, fp)}px, 0)`;
}

// ---------------------------------------------------------------------------
// Master render
// ---------------------------------------------------------------------------
const fadeNavy = $('#fade-navy');

function renderAt(t) {
  const time = clamp(t, 0, DURATION);
  renderBackground(time);
  renderScenes(time);
  renderHook(time);
  renderReveal(time);
  renderPhone(time);
  renderCaptions(time);
  renderConfettiAt(time);
  renderMontage(time);
  renderEndcard(time);
  fadeNavy.style.opacity = String(E.easeInOutCubic(prog(time, DURATION - 0.9, DURATION - 0.02)));
  renderMotion(time);
  const waits = pendingSeeks.splice(0);
  return Promise.all(waits).then(() => true);
}

const ready = (async () => {
  const fontSpecs = [
    '400 40px "Fredoka"',
    '500 40px "Fredoka"',
    '600 40px "Fredoka"',
    '400 40px "Nunito"',
    '600 40px "Nunito"',
    '700 40px "Nunito"',
    '800 40px "Nunito"',
  ];
  await Promise.all(fontSpecs.map((f) => document.fonts.load(f)));
  await document.fonts.ready;
  const imgs = [...document.images];
  await Promise.all(
    imgs.map(async (img) => {
      const src = img.getAttribute('src') || '(inline image)';
      try {
        await img.decode();
      } catch {
        throw new Error(`Image failed to load: ${src}`);
      }
      if (!img.naturalWidth || !img.naturalHeight) {
        throw new Error(`Image has no pixels: ${src}`);
      }
    }),
  );
  const videos = [...document.querySelectorAll('video')];
  await Promise.all(
    videos.map(
      (v) =>
        new Promise((resolve, reject) => {
          const src = v.getAttribute('src') || '(inline video)';
          if (v.error) {
            reject(new Error(`Video failed to load: ${src}`));
            return;
          }
          if (v.readyState >= 2) {
            resolve();
            return;
          }
          const ok = () => {
            cleanup();
            resolve();
          };
          const fail = () => {
            cleanup();
            reject(new Error(`Video failed to load: ${src}`));
          };
          const cleanup = () => {
            v.removeEventListener('loadeddata', ok);
            v.removeEventListener('error', fail);
          };
          v.addEventListener('loadeddata', ok, { once: true });
          v.addEventListener('error', fail, { once: true });
        }),
    ),
  );
  await renderAt(0);
  return true;
})();

window.__promo = {
  duration: DURATION,
  width: WIDTH,
  height: HEIGHT,
  fps: FPS,
  stillTimes: STILL_TIMES,
  ready,
  renderAt,
};
