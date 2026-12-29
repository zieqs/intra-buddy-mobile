// Pure timeline model for the INTRA Buddy promo video.
// Every animation is a function of t (seconds); nothing here touches the DOM.

export const WIDTH = 1080;
export const HEIGHT = 1920;
export const FPS = 30;
export const DURATION = 42;
export const BPM = 120;

export const SCENES = [
  { id: 'hook', start: 0, end: 6 },
  { id: 'reveal', start: 6, end: 12 },
  { id: 'journey', start: 12, end: 18 },
  { id: 'logbook', start: 18, end: 28 },
  { id: 'montage', start: 28, end: 36 },
  { id: 'endcard', start: 36, end: 42 },
];

export const MONTAGE_CUTS = [
  { id: 'jobs', label: 'Jobs', sub: 'Track every application', start: 28, end: 30 },
  { id: 'docs', label: 'Docs', sub: 'Your document wallet', start: 30, end: 32 },
  { id: 'alerts', label: 'Alerts', sub: 'Never miss a notice', start: 32, end: 34 },
  { id: 'buddy', label: 'Ask Buddy', sub: 'Answers in seconds', start: 34, end: 36 },
];

export const STILL_TIMES = [
  0.5, 2, 4, 7, 8.5, 10.5, 12.5, 14.5, 16.5, 19, 20.3, 22, 25, 28.5, 31, 33,
  34.8, 37, 39, 41.8,
];

export function clamp(x, lo, hi) {
  return Math.min(hi, Math.max(lo, x));
}

export function frameCount() {
  return Math.round(DURATION * FPS);
}

export function frameTime(n) {
  return n / FPS;
}

function sceneById(sceneId) {
  return SCENES.find((scene) => scene.id === sceneId);
}

export function sceneAt(t) {
  const time = clamp(t, 0, DURATION);
  for (const scene of SCENES) {
    if (time >= scene.start && time < scene.end) return scene;
  }
  // t === DURATION lands on the final scene.
  return SCENES[SCENES.length - 1];
}

export function sceneLocalTime(sceneId, t) {
  const scene = sceneById(sceneId);
  if (!scene) throw new Error(`Unknown scene: ${sceneId}`);
  return clamp(t - scene.start, 0, scene.end - scene.start);
}

export function sceneProgress(sceneId, t) {
  const scene = sceneById(sceneId);
  if (!scene) throw new Error(`Unknown scene: ${sceneId}`);
  const duration = scene.end - scene.start;
  return clamp((t - scene.start) / duration, 0, 1);
}

export function montageAt(t) {
  for (const cut of MONTAGE_CUTS) {
    if (t >= cut.start && t < cut.end) return cut;
  }
  return null;
}

export const easing = {
  linear: (x) => x,
  easeInQuad: (x) => x * x,
  easeOutCubic: (x) => 1 - Math.pow(1 - x, 3),
  easeInOutCubic: (x) =>
    x < 0.5 ? 4 * x * x * x : 1 - Math.pow(-2 * x + 2, 3) / 2,
  easeOutBack: (x) => {
    if (x === 0 || x === 1) return x;
    const c1 = 1.70158;
    const c3 = c1 + 1;
    return 1 + c3 * Math.pow(x - 1, 3) + c1 * Math.pow(x - 1, 2);
  },
  easeOutExpo: (x) => (x >= 1 ? 1 : 1 - Math.pow(2, -10 * x)),
};
