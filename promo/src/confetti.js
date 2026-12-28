// Deterministic canvas-2D confetti burst for the Logbook payoff (t = 14.0 s).

const DEFAULT_COLORS = ['#2563EB', '#10BFC0', '#FFC53D', '#FFFFFF', '#60A5FA', '#F4F8FF'];
const COUNT = 150;

function mulberry32(seed) {
  let a = seed >>> 0;
  return function random() {
    a |= 0;
    a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

const PARTICLES = (() => {
  const rnd = mulberry32(20261228);
  const particles = [];
  for (let i = 0; i < COUNT; i++) {
    const angle = ((-90 + (rnd() - 0.5) * 156) * Math.PI) / 180;
    const speed = 380 + rnd() * 1120;
    particles.push({
      x: (rnd() - 0.5) * 380,
      y: (rnd() - 0.5) * 140,
      vx: Math.cos(angle) * speed,
      vy: Math.sin(angle) * speed,
      size: 12 + rnd() * 18,
      colorIdx: Math.floor(rnd() * 64),
      rot: rnd() * Math.PI * 2,
      vr: (rnd() - 0.5) * 15,
      shape: Math.floor(rnd() * 3),
      delay: rnd() * 0.14,
      wobble: rnd() * Math.PI * 2,
      flip: 3 + rnd() * 7,
    });
  }
  return particles;
})();

export function renderConfetti(ctx, t, { burstTime, colors = DEFAULT_COLORS, width, height, originX, originY } = {}) {
  ctx.clearRect(0, 0, width, height);
  const elapsed = t - burstTime;
  if (elapsed < 0 || elapsed > 3.0) return;

  const ox = originX ?? width / 2;
  const oy = originY ?? height * 0.44;
  const k = 1.15; // drag
  const gravity = 1500;
  const fade = elapsed > 2.2 ? Math.max(0, 1 - (elapsed - 2.2) / 0.8) : 1;

  for (const p of PARTICLES) {
    const e = Math.max(0, elapsed - p.delay);
    if (e <= 0) continue;

    const damp = (1 - Math.exp(-k * e)) / k;
    const x = ox + p.x + p.vx * damp + Math.sin(p.wobble + e * 5) * 16 * Math.min(1, e * 2);
    const y = oy + p.y + p.vy * damp + gravity * e * e * 0.5;
    if (y > height + 70 || y < -90) continue;

    const rot = p.rot + p.vr * e;
    const flip = Math.cos(p.flip * e + p.wobble);
    const color = colors[p.colorIdx % colors.length];

    ctx.save();
    ctx.globalAlpha = fade;
    ctx.translate(x, y);
    ctx.rotate(rot);
    ctx.fillStyle = color;

    if (p.shape === 0) {
      // rectangle with tumble
      const w = p.size;
      const h = p.size * 0.58;
      ctx.scale(1, Math.max(0.25, Math.abs(flip)));
      ctx.fillRect(-w / 2, -h / 2, w, h);
    } else if (p.shape === 1) {
      // circle
      ctx.beginPath();
      ctx.ellipse(0, 0, p.size * 0.36, p.size * 0.36 * Math.max(0.3, Math.abs(flip)), 0, 0, Math.PI * 2);
      ctx.fill();
    } else {
      // long streamer strip
      const w = p.size * 0.3;
      const h = p.size * 1.15;
      ctx.rotate(flip * 0.25);
      ctx.fillRect(-w / 2, -h / 2, w, h);
    }
    ctx.restore();
  }
}
