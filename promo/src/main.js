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
  glowA.style.transform = `translate(${Math.sin(t * 0.35) * 40}px, ${Math.cos(t * 0.3) * 36}px) scale(${1 + 0.06 * Math.sin(t * 0.28)})`;
  glowB.style.transform = `translate(${Math.cos(t * 0.3 + 1) * 54}px, ${Math.sin(t * 0.26) * 44}px) scale(${1 + 0.08 * Math.sin(t * 0.24 + 1.2)})`;
  glowC.style.transform = `translate(${Math.sin(t * 0.24 + 2) * 40}px, ${Math.cos(t * 0.22 + 0.5) * 30}px) scale(${1 + 0.07 * Math.sin(t * 0.32 + 2.3)})`;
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
    const exit = 1 - E.easeInOutCubic(prog(t, 27.1, 27.95));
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
// Hook scene (0-4 s)
// ---------------------------------------------------------------------------
const hookInner = $('#hook-inner');
const hookTitle = $('.hook-title');
const hookCards = [
  { el: $('#hcard-doc'), enterAt: 0.05, fromX: -70, fromY: 30, enterRot: -12, rot: -7, driftY: 14, driftRot: 1.4, period: 4.2, phase: 0.2 },
  { el: $('#hcard-chat'), enterAt: 0.18, fromX: 90, fromY: 24, enterRot: 10, rot: 5, driftY: 16, driftRot: 1.2, period: 4.8, phase: 1.4 },
  { el: $('#hcard-alert'), enterAt: 0.32, fromX: -80, fromY: 30, enterRot: 9, rot: 4, driftY: 13, driftRot: 1.5, period: 4.4, phase: 2.6 },
  { el: $('#hcard-job'), enterAt: 0.46, fromX: 90, fromY: 28, enterRot: -10, rot: -5, driftY: 15, driftRot: 1.3, period: 5.0, phase: 0.9 },
];

function renderHook(t) {
  const local = t;
  if (local > 4.4) return;

  hookInner.style.transform = `scale(${1 + 0.045 * (local / 4)})`;

  for (const c of hookCards) {
    const p = E.easeOutCubic(prog(local, c.enterAt, c.enterAt + 0.55));
    const wobble = Math.sin((local / c.period) * Math.PI * 2 + c.phase);
    const x = lerp(c.fromX, 0, p) + Math.sin((local + c.phase) * 0.9) * 6;
    const y = lerp(c.fromY, 0, p) + wobble * c.driftY;
    const rot = lerp(c.enterRot, c.rot, p) + wobble * c.driftRot;
    const scale = lerp(0.92, 1, p);
    c.el.style.opacity = String(p);
    c.el.style.transform = `translate3d(${x}px, ${y}px, 0) rotate(${rot}deg) scale(${scale})`;
  }

  const tp = E.easeOutCubic(prog(local, 0, 0.55));
  hookTitle.style.opacity = '1';
  hookTitle.style.transform = `translate3d(0, ${lerp(40, 0, tp)}px, 0) scale(${lerp(0.94, 1, tp)})`;
}

// ---------------------------------------------------------------------------
// Reveal scene (4-8 s)
// ---------------------------------------------------------------------------
const revealBloom = $('#reveal-bloom');
const revealRing = $('#reveal-ring');
const revealIconWrap = $('#reveal-icon-wrap');
const revealTitle = $('#reveal-title');
const revealSub = $('#reveal-sub');

function renderReveal(t) {
  const local = t - 4;
  if (local < -0.3 || local > 4.4) return;

  const bp = E.easeOutCubic(prog(local, 0, 0.9));
  revealBloom.style.opacity = String(lerp(0.2, 0.95, bp));
  revealBloom.style.transform = `scale(${lerp(0.55, 1.05, bp) + 0.02 * Math.sin(local * 1.5)})`;

  const rp = E.easeOutCubic(prog(local, 0.1, 1.0));
  revealRing.style.opacity = String(0.9 * rp);
  revealRing.style.transform = `scale(${lerp(0.7, 1.0, rp) + 0.03 * Math.sin(local * 1.8)})`;

  const ip = prog(local, 0, 0.65);
  const pop = E.easeOutBack(ip);
  const iconScale = lerp(0.4, 1, pop);
  const iconRot = lerp(-14, 0, E.easeOutCubic(prog(local, 0, 0.7)));
  const floatY = Math.sin(local * 1.6) * 8 * prog(local, 0.7, 1.2);
  revealIconWrap.style.opacity = String(clamp(prog(local, 0, 0.2)));
  revealIconWrap.style.transform = `translate3d(0, ${floatY}px, 0) rotate(${iconRot}deg) scale(${iconScale})`;

  const tp = E.easeOutCubic(prog(local, 0.35, 0.95));
  revealTitle.style.opacity = String(tp);
  revealTitle.style.transform = `translate3d(0, ${lerp(56, 0, tp)}px, 0) scale(${lerp(0.96, 1, tp)})`;

  const sp = E.easeOutCubic(prog(local, 0.55, 1.15));
  revealSub.style.opacity = String(sp);
  revealSub.style.transform = `translate3d(0, ${lerp(40, 0, sp)}px, 0)`;
}

// ---------------------------------------------------------------------------
// Phone mockup + Journey (8-12 s) + Logbook (12-18 s)
// ---------------------------------------------------------------------------
const phonePersp = $('#phone-persp');
const phone = $('#phone');
const phoneHalo = $('#phone-halo');
const screenImgs = Object.fromEntries(
  [...document.querySelectorAll('.screen-img')].map((el) => [el.dataset.screen, el]),
);
const phoneCallout = $('#phone-callout');
const tapDot = $('#tap-dot');
const tapCore = $('.tap-core', tapDot);
const tapRing = $('.tap-ring', tapDot);
let currentScreen = null;
const phoneStatus = $('.phone-status');

function setScreen(name) {
  if (currentScreen === name) return;
  currentScreen = name;
  for (const [key, el] of Object.entries(screenImgs)) {
    el.style.display = key === name ? 'block' : 'none';
  }
  phoneStatus.classList.toggle('on-blue', name === 'logbook-submitted');
}

function renderPhone(t) {
  const visible = t >= 7.85 && t <= 24.15;
  phonePersp.style.display = visible ? 'block' : 'none';
  phoneHalo.style.display = visible ? 'block' : 'none';
  if (!visible) return;

  let screen = 'journey';
  let x = 0;
  let y = 0;
  let rx = 0;
  let ry = 0;
  let rz = 0;
  let scale = 1;
  let opacity = 1;

  phoneCallout.style.opacity = '0';
  tapDot.style.opacity = '0';

  if (t < 12) {
    // Journey: rises and rotates into a 3D-tilted pose, then drifts.
    const p = E.easeOutCubic(prog(t, 8.0, 9.0));
    const drift = prog(t, 9.0, 9.4);
    ry = lerp(-34, -16, p) + 4 * Math.sin((t - 9) * 0.55) * drift;
    rx = lerp(12, 5, p) + 1.2 * Math.sin((t - 9) * 0.7 + 1) * drift;
    rz = lerp(-8, -2.5, p) + 1.2 * Math.sin((t - 9) * 0.5) * drift;
    y = lerp(190, 0, p) + 8 * Math.sin((t - 9) * 1.1) * drift;
    scale = lerp(0.78, 0.95, p) + 0.02 * prog(t, 9, 12);
    opacity = clamp(prog(t, 7.88, 8.15));
    screen = 'journey';

    // Callout ring over the "Week 9 / Open week 9" card (9.2-10.65 s)
    const cp = E.easeOutCubic(prog(t, 9.2, 9.45)) * (1 - E.easeInOutCubic(prog(t, 10.4, 10.65)));
    phoneCallout.style.opacity = String(cp);
    phoneCallout.style.transform = `scale(${1 + 0.015 * Math.sin((t - 9.2) * 6)})`;
  } else if (t < 18) {
    // Logbook: levels out, tap indicator presses "Mark submitted", then celebration + confetti.
    screen = t < 14.0 ? 'logbook' : 'logbook-submitted';
    const q = E.easeOutCubic(prog(t, 12.0, 13.0));
    const drift = prog(t, 13.0, 13.4);
    ry = lerp(-12.6, -3, q) + 1.2 * Math.sin((t - 13) * 0.9) * drift;
    rx = lerp(5.9, 1, q);
    rz = lerp(-1.3, 0, q);
    const popWindow = prog(t, 14.0, 14.42);
    const pop = t >= 14.0 && t < 14.42 ? Math.sin(popWindow * Math.PI) : 0;
    y = lerp(-1.3, 0, q) + 4 * Math.sin((t - 13) * 1.5) * drift - pop * 14;
    scale = lerp(0.97, 1.0, q) + 0.035 * pop + 0.04 * prog(t, 14.5, 18);

    // Tap indicator (13.15-14.08 s) over the "Mark submitted" button
    const tapIn = E.easeOutCubic(prog(t, 13.15, 13.35));
    const tapOut = 1 - E.easeInOutCubic(prog(t, 13.95, 14.08));
    const tapAlpha = tapIn * tapOut;
    tapDot.style.opacity = String(tapAlpha);
    const press = 1 - 0.18 * Math.sin(prog(t, 13.55, 13.85) * Math.PI);
    tapCore.style.transform = `scale(${press})`;
    const ringP = prog(t, 13.72, 14.05);
    tapRing.style.opacity = ringP > 0 && ringP < 1 ? String((1 - ringP) * 0.95) : '0';
    tapRing.style.transform = `scale(${lerp(0.55, 2.4, E.easeOutCubic(ringP))})`;
  } else {
    // Montage camera moves (18-24 s); one pose per cut.
    const cut = montageAt(t) || MONTAGE_CUTS[MONTAGE_CUTS.length - 1];
    screen = cut.id;
    const local = t - cut.start;
    const q = E.easeOutCubic(prog(local, 0, 0.34));
    if (cut.id === 'jobs') {
      ry = lerp(20, -9, q);
      rx = lerp(6, 3, q);
      rz = lerp(4, -2, q);
      x = lerp(120, 0, q);
      y = -8 + 6 * Math.sin(local * 2);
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
      scale = lerp(0.95, 1.03, E.easeOutBack(prog(local, 0, 0.3)));
    } else {
      ry = 6 + 1.5 * Math.sin(local * 1.6);
      rx = 2;
      rz = 1.5 * Math.sin(local * 1.3);
      x = 0;
      y = -18 + 8 * Math.sin(local * 1.5);
      scale = 1.0;
    }
    opacity = 1 - E.easeInOutCubic(prog(t, 23.88, 24.12));
  }

  setScreen(screen);
  phone.style.opacity = String(opacity);
  phone.style.transform =
    `translate3d(${x}px, ${y}px, 0) rotateX(${rx}deg) rotateY(${ry}deg) rotateZ(${rz}deg) scale(${scale})`;
  phoneHalo.style.opacity = String(0.92 * opacity);
  phoneHalo.style.transform = `scale(${0.92 + 0.06 * Math.sin(t * 0.9)})`;
}

// ---------------------------------------------------------------------------
// Captions for Journey + Logbook
// ---------------------------------------------------------------------------
const captionJourney = $('#caption-journey');
const captionLogbook = $('#caption-logbook');

function renderCaptions(t) {
  {
    const p = E.easeOutCubic(prog(t, 8.45, 9.05));
    const out = 1 - E.easeInOutCubic(prog(t, 11.7, 12.0));
    captionJourney.style.opacity = String(p * out);
    captionJourney.style.transform = `translate3d(0, ${lerp(46, 0, p)}px, 0)`;
  }
  {
    const p = E.easeOutCubic(prog(t, 12.2, 12.8));
    const out = 1 - E.easeInOutCubic(prog(t, 17.65, 17.95));
    captionLogbook.style.opacity = String(p * out);
    captionLogbook.style.transform = `translate3d(0, ${lerp(46, 0, p)}px, 0)`;
  }
}

// ---------------------------------------------------------------------------
// Confetti layer (14.0-17.3 s)
// ---------------------------------------------------------------------------
const confettiCanvas = $('#confetti');
const confettiCtx = confettiCanvas.getContext('2d');
let confettiOn = false;

function renderConfettiAt(t) {
  const active = t >= 14.0 && t < 17.3;
  if (active) {
    confettiCanvas.style.display = 'block';
    renderConfetti(confettiCtx, t, {
      burstTime: 14.0,
      colors: ['#2563EB', '#10BFC0', '#FFC53D', '#FFFFFF', '#60A5FA', '#F4F8FF'],
      width: WIDTH,
      height: HEIGHT,
      originX: 540,
      originY: 800,
    });
    confettiOn = true;
  } else if (confettiOn) {
    confettiCtx.clearRect(0, 0, WIDTH, HEIGHT);
    confettiCanvas.style.display = 'none';
    confettiOn = false;
  }
}

// ---------------------------------------------------------------------------
// Montage labels + cut accents (18-24 s)
// ---------------------------------------------------------------------------
const montageLabels = Object.fromEntries(
  [...document.querySelectorAll('.m-label')].map((el) => [el.dataset.cut, el]),
);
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
    const pop = E.easeOutBack(clamp(local / 0.3));
    el.style.display = 'block';
    el.style.opacity = String(clamp(local / 0.1));
    el.style.transform = `translate3d(0, ${lerp(30, 0, E.easeOutCubic(clamp(local / 0.22)))}px, 0) scale(${lerp(0.82, 1, pop)})`;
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
    glowB.style.transform = `translate(${bx}px, ${by}px) scale(${1.05 + 0.04 * Math.sin(t * 2.1)})`;
    glowB.style.opacity = String(0.9 + 0.1 * Math.sin(t * 1.7 + cutIdx));
    glowC.style.transform = `translate(${-bx * 0.6}px, ${-by * 0.5}px) scale(1.08)`;
    glowC.style.opacity = String(0.85 + 0.15 * Math.sin(t * 1.4 + 1 + cutIdx));
  }
}

// ---------------------------------------------------------------------------
// End card (24-28 s)
// ---------------------------------------------------------------------------
const endcardInner = $('#endcard-inner');
const endcardHalo = $('#endcard-halo');
const endcardMarkWrap = $('#endcard-mark-wrap');
const endcardTitle = $('#endcard-title');
const endcardTagline = $('#endcard-tagline');
const endcardRule = $('#endcard-rule');
const endcardFyp = $('#endcard-fyp');

function renderEndcard(t) {
  const local = t - 24;
  if (local < -0.3) return;

  endcardInner.style.transform = `scale(${1 + 0.018 * clamp(local / 4)})`;

  const haloP = E.easeOutCubic(clamp(local / 0.9));
  endcardHalo.style.opacity = String(lerp(0.2, 1, haloP));
  endcardHalo.style.transform = `scale(${lerp(0.6, 1.05, haloP)})`;

  const mp = E.easeOutBack(clamp(local / 0.7));
  endcardMarkWrap.style.opacity = String(clamp(local / 0.2));
  endcardMarkWrap.style.transform =
    `translate3d(0, ${Math.sin(local * 1.5) * 8 * clamp((local - 0.7) / 0.5)}px, 0) rotate(${lerp(-8, 0, E.easeOutCubic(clamp(local / 0.7)))}deg) scale(${lerp(0.4, 1, mp)})`;

  const tp = E.easeOutCubic(clamp((local - 0.35) / 0.6));
  endcardTitle.style.opacity = String(tp);
  endcardTitle.style.transform = `translate3d(0, ${lerp(60, 0, tp)}px, 0) scale(${lerp(0.96, 1, tp)})`;

  const gp = E.easeOutCubic(clamp((local - 0.55) / 0.6));
  endcardTagline.style.opacity = String(gp);
  endcardTagline.style.transform = `translate3d(0, ${lerp(40, 0, gp)}px, 0)`;

  const rp = E.easeOutCubic(clamp((local - 0.7) / 0.5));
  endcardRule.style.opacity = String(rp);
  endcardRule.style.transform = `scaleX(${lerp(0.2, 1, rp)})`;

  const fp = E.easeOutCubic(clamp((local - 0.8) / 0.55));
  endcardFyp.style.opacity = String(fp);
  endcardFyp.style.transform = `translate3d(0, ${lerp(24, 0, fp)}px, 0)`;
}

// ---------------------------------------------------------------------------
// Master render
// ---------------------------------------------------------------------------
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
  renderAt(0);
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
