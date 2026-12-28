import { WIDTH, HEIGHT, FPS, DURATION, SCENES, STILL_TIMES, easing } from './timeline.js';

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
// Master render
// ---------------------------------------------------------------------------
function renderAt(t) {
  const time = clamp(t, 0, DURATION);
  renderBackground(time);
  renderScenes(time);
  renderHook(time);
  renderReveal(time);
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
  await Promise.all(imgs.map((img) => (img.decode ? img.decode().catch(() => {}) : Promise.resolve())));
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
