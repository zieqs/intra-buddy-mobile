#!/usr/bin/env node
// Render the INTRA Buddy promo: stills via Playwright, or the full MP4 via FFmpeg.
//
// Usage:
//   node tools/render.mjs --stills [0.5,2,5,...]   -> out/stills/still-<t>.png
//   node tools/render.mjs --video [--out path] [--audio path]
//                                                   -> out/intra-buddy-promo-9x16.mp4
import { createServer } from 'node:http';
import { mkdir, readFile, rm } from 'node:fs/promises';
import { existsSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { spawnSync } from 'node:child_process';
import { chromium } from 'playwright';
import { WIDTH, HEIGHT, FPS, STILL_TIMES, frameCount, frameTime } from '../src/timeline.js';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const PROMO = path.resolve(HERE, '..');
const SRC = path.join(PROMO, 'src');
const OUT = path.join(PROMO, 'out');

const MIME = {
  '.html': 'text/html; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.mjs': 'text/javascript; charset=utf-8',
  '.json': 'application/json',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.svg': 'image/svg+xml',
  '.ttf': 'font/ttf',
  '.wav': 'audio/wav',
};

function parseArgs(argv) {
  const opts = { mode: null, stills: STILL_TIMES, out: path.join(OUT, 'intra-buddy-promo-9x16.mp4'), audio: path.join(SRC, 'audio', 'promo-beat.wav') };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === '--stills') {
      opts.mode = 'stills';
      const next = argv[i + 1];
      if (next && !next.startsWith('--')) {
        opts.stills = next.split(',').map((s) => Number(s.trim())).filter((n) => Number.isFinite(n));
        i++;
      }
    } else if (a === '--video') {
      opts.mode = 'video';
    } else if (a === '--out') {
      opts.out = path.resolve(argv[++i]);
    } else if (a === '--audio') {
      opts.audio = path.resolve(argv[++i]);
    } else {
      throw new Error(`Unknown argument: ${a}`);
    }
  }
  if (!opts.mode) throw new Error('Pass --stills or --video');
  if (opts.mode === 'stills' && opts.stills.length === 0) throw new Error('No still times given');
  return opts;
}

function startServer(root) {
  const server = createServer(async (req, res) => {
    try {
      const url = new URL(req.url, 'http://127.0.0.1');
      let p = decodeURIComponent(url.pathname);
      if (p === '/') p = '/index.html';
      const file = path.normalize(path.join(root, p));
      if (!file.startsWith(root)) {
        res.writeHead(403);
        res.end('forbidden');
        return;
      }
      const data = await readFile(file);
      const type = MIME[path.extname(file)] ?? 'application/octet-stream';
      const range = req.headers.range;
      if (typeof range === 'string') {
        const m = /^bytes=(\d*)-(\d*)$/.exec(range);
        if (!m) {
          res.writeHead(416, { 'Content-Range': `bytes */${data.length}` });
          res.end();
          return;
        }
        let start = m[1] === '' ? null : Number(m[1]);
        let end = m[2] === '' ? null : Number(m[2]);
        if (start === null && end === null) {
          res.writeHead(416, { 'Content-Range': `bytes */${data.length}` });
          res.end();
          return;
        }
        if (start === null) {
          start = Math.max(0, data.length - end);
          end = data.length - 1;
        } else if (end === null || end >= data.length) {
          end = data.length - 1;
        }
        if (start > end || start >= data.length) {
          res.writeHead(416, { 'Content-Range': `bytes */${data.length}` });
          res.end();
          return;
        }
        res.writeHead(206, {
          'Content-Type': type,
          'Content-Range': `bytes ${start}-${end}/${data.length}`,
          'Accept-Ranges': 'bytes',
          'Content-Length': end - start + 1,
          'Cache-Control': 'no-store',
        });
        res.end(data.subarray(start, end + 1));
        return;
      }
      res.writeHead(200, {
        'Content-Type': type,
        'Content-Length': data.length,
        'Accept-Ranges': 'bytes',
        'Cache-Control': 'no-store',
      });
      res.end(data);
    } catch {
      res.writeHead(404);
      res.end('not found');
    }
  });
  return new Promise((resolve) => {
    server.listen(0, '127.0.0.1', () => resolve({ server, port: server.address().port }));
  });
}

async function openPage(port) {
  const browser = await chromium.launch();
  const context = await browser.newContext({
    viewport: { width: WIDTH, height: HEIGHT },
    deviceScaleFactor: 1,
  });
  const page = await context.newPage();
  page.on('pageerror', (err) => console.error('[page error]', err.message));
  page.on('console', (msg) => {
    if (msg.type() === 'error') console.error('[console]', msg.text());
  });
  await page.goto(`http://127.0.0.1:${port}/index.html`, { waitUntil: 'load' });
  await page.evaluate(() => window.__promo.ready);
  return { browser, page };
}

async function capture(page, t, file) {
  await page.evaluate(async (time) => {
    await window.__promo.renderAt(time);
    await new Promise((resolve) => requestAnimationFrame(() => requestAnimationFrame(resolve)));
  }, t);
  await page.screenshot({ path: file, type: 'png' });
}

function stillLabel(t) {
  return String(Number(t));
}

async function main() {
  const opts = parseArgs(process.argv.slice(2));
  const { server, port } = await startServer(SRC);
  const { browser, page } = await openPage(port);
  try {
    if (opts.mode === 'stills') {
      const dir = path.join(OUT, 'stills');
      await mkdir(dir, { recursive: true });
      for (const t of opts.stills) {
        const file = path.join(dir, `still-${stillLabel(t)}.png`);
        await capture(page, t, file);
        console.log(`still ${t}s -> ${path.relative(PROMO, file)}`);
      }
      return;
    }

    if (!existsSync(opts.audio)) {
      throw new Error(`Audio file missing: ${opts.audio} (run tools/make_music.py)`);
    }
    const framesDir = path.join(OUT, 'frames');
    await rm(framesDir, { recursive: true, force: true });
    await mkdir(framesDir, { recursive: true });
    const total = frameCount();
    const started = Date.now();
    for (let i = 0; i < total; i++) {
      const file = path.join(framesDir, `frame-${String(i).padStart(5, '0')}.png`);
      await capture(page, frameTime(i), file);
      if (i % 60 === 0 || i === total - 1) {
        const elapsed = ((Date.now() - started) / 1000).toFixed(1);
        console.log(`frame ${i + 1}/${total} (${elapsed}s)`);
      }
    }
    await mkdir(path.dirname(opts.out), { recursive: true });
    const ff = spawnSync(
      'ffmpeg',
      [
        '-y',
        '-framerate', String(FPS),
        '-i', path.join(framesDir, 'frame-%05d.png'),
        '-i', opts.audio,
        '-c:v', 'libx264',
        '-pix_fmt', 'yuv420p',
        '-crf', '18',
        '-preset', 'slow',
        '-c:a', 'aac',
        '-b:a', '192k',
        '-shortest',
        '-movflags', '+faststart',
        opts.out,
      ],
      { encoding: 'utf8' },
    );
    if (ff.status !== 0) {
      console.error(ff.stderr);
      throw new Error(`ffmpeg failed with status ${ff.status}`);
    }
    console.log(`video -> ${path.relative(PROMO, opts.out)}`);
  } finally {
    await browser.close();
    server.close();
  }
}

main().catch((err) => {
  console.error(err.stack || String(err));
  process.exit(1);
});
