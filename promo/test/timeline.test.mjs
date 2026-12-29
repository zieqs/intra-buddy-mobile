import test from 'node:test';
import assert from 'node:assert/strict';
import {
  WIDTH, HEIGHT, FPS, DURATION, BPM,
  SCENES, MONTAGE_CUTS, STILL_TIMES,
  frameCount, frameTime, sceneAt, sceneLocalTime, sceneProgress,
  montageAt, easing,
} from '../src/timeline.js';

test('constants match the video spec', () => {
  assert.equal(WIDTH, 1080);
  assert.equal(HEIGHT, 1920);
  assert.equal(FPS, 30);
  assert.equal(DURATION, 42);
  assert.equal(BPM, 120);
});

test('SCENES ids and boundaries match the cut list and are contiguous', () => {
  const expected = [
    { id: 'hook', start: 0, end: 6 },
    { id: 'reveal', start: 6, end: 12 },
    { id: 'journey', start: 12, end: 18 },
    { id: 'logbook', start: 18, end: 28 },
    { id: 'montage', start: 28, end: 36 },
    { id: 'endcard', start: 36, end: 42 },
  ];
  assert.deepEqual(SCENES, expected);
  for (let i = 1; i < SCENES.length; i++) {
    assert.equal(SCENES[i].start, SCENES[i - 1].end);
  }
});

test('frame math covers exactly 1260 frames', () => {
  assert.equal(frameCount(), 1260);
  assert.equal(frameTime(0), 0);
  assert.ok(frameTime(1259) < 42);
});

test('sceneAt resolves boundaries and clamps out-of-range times', () => {
  const cases = [
    [0, 'hook'], [5.99, 'hook'], [6, 'reveal'], [11.99, 'reveal'],
    [12, 'journey'], [17.99, 'journey'], [18, 'logbook'], [27.99, 'logbook'],
    [28, 'montage'], [35.99, 'montage'], [36, 'endcard'], [41.99, 'endcard'],
    [42, 'endcard'], [-1, 'hook'], [100, 'endcard'],
  ];
  for (const [t, id] of cases) {
    assert.equal(sceneAt(t).id, id, `sceneAt(${t})`);
  }
});

test('sceneLocalTime and sceneProgress clamp to the scene', () => {
  assert.equal(sceneLocalTime('journey', 13), 1);
  assert.equal(sceneLocalTime('journey', 10), 0);
  assert.equal(sceneLocalTime('journey', 19), 6);
  assert.equal(sceneProgress('logbook', 23), 0.5);
});

test('montageAt resolves the four cuts and labels', () => {
  assert.equal(montageAt(27.9), null);
  assert.equal(montageAt(36), null);
  assert.equal(montageAt(28).id, 'jobs');
  assert.equal(montageAt(29.99).id, 'jobs');
  assert.equal(montageAt(30).id, 'docs');
  assert.equal(montageAt(32).id, 'alerts');
  assert.equal(montageAt(34).id, 'buddy');
  assert.equal(montageAt(35.99).id, 'buddy');
  assert.deepEqual(MONTAGE_CUTS, [
    { id: 'jobs', label: 'Jobs', sub: 'Track every application', start: 28, end: 30 },
    { id: 'docs', label: 'Docs', sub: 'Your document wallet', start: 30, end: 32 },
    { id: 'alerts', label: 'Alerts', sub: 'Never miss a notice', start: 32, end: 34 },
    { id: 'buddy', label: 'Ask Buddy', sub: 'Answers in seconds', start: 34, end: 36 },
  ]);
});

test('STILL_TIMES is sorted and within the duration', () => {
  assert.deepEqual(STILL_TIMES, [...STILL_TIMES].sort((a, b) => a - b));
  for (const t of STILL_TIMES) {
    assert.ok(t >= 0 && t < 42, `still time ${t}`);
  }
});

test('easings have correct endpoints and shapes', () => {
  const { linear, easeOutCubic, easeInOutCubic, easeOutBack, easeOutExpo, easeInQuad } = easing;
  assert.ok(Math.abs(linear(0.3) - 0.3) < 1e-12);
  assert.equal(easeOutCubic(0), 0);
  assert.ok(Math.abs(easeOutCubic(1) - 1) < 1e-9);
  let prev = -Infinity;
  for (let i = 0; i <= 10; i++) {
    const v = easeOutCubic(i / 10);
    assert.ok(v >= prev, 'easeOutCubic monotonic');
    prev = v;
  }
  assert.ok(Math.abs(easeInOutCubic(0.5) - 0.5) < 1e-9);
  assert.equal(easeOutBack(0), 0);
  assert.ok(Math.abs(easeOutBack(1) - 1) < 1e-9);
  assert.equal(easeOutExpo(1), 1);
  assert.equal(easeInQuad(0.5), 0.25);
});
