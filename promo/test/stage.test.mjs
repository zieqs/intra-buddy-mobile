import test from 'node:test';
import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { chromium } from 'playwright';

const SRC = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', 'src');
const MIME = {
  '.html': 'text/html; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.png': 'image/png',
  '.ttf': 'font/ttf',
};

function startServer() {
  const server = createServer(async (req, res) => {
    try {
      const url = new URL(req.url, 'http://127.0.0.1');
      let p = decodeURIComponent(url.pathname);
      if (p === '/') p = '/index.html';
      const file = path.normalize(path.join(SRC, p));
      if (!file.startsWith(SRC)) {
        res.writeHead(403);
        res.end();
        return;
      }
      const data = await readFile(file);
      const type = MIME[path.extname(file)] ?? 'application/octet-stream';
      const range = req.headers.range;
      if (typeof range === 'string') {
        const m = /^bytes=(\d*)-(\d*)$/.exec(range);
        if (m) {
          let start = m[1] === '' ? null : Number(m[1]);
          let end = m[2] === '' ? null : Number(m[2]);
          if (start === null && end !== null) {
            start = Math.max(0, data.length - end);
            end = data.length - 1;
          } else if (end === null || end >= data.length) {
            end = data.length - 1;
          }
          if (start !== null && start <= end && start < data.length) {
            res.writeHead(206, {
              'Content-Type': type,
              'Content-Range': `bytes ${start}-${end}/${data.length}`,
              'Accept-Ranges': 'bytes',
              'Content-Length': end - start + 1,
            });
            res.end(data.subarray(start, end + 1));
            return;
          }
          res.writeHead(416, { 'Content-Range': `bytes */${data.length}` });
          res.end();
          return;
        }
      }
      res.writeHead(200, {
        'Content-Type': type,
        'Content-Length': data.length,
        'Accept-Ranges': 'bytes',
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

test('stage readiness resolves once fonts and images are ready', async () => {
  const { server, port } = await startServer();
  const browser = await chromium.launch();
  try {
    const page = await browser.newPage({ viewport: { width: 1080, height: 1920 } });
    await page.goto(`http://127.0.0.1:${port}/index.html`, { waitUntil: 'load' });
    const ok = await page.evaluate(async () => {
      const ready = await window.__promo.ready;
      const fontsOk = document.fonts.check('600 40px "Fredoka"') && document.fonts.check('700 40px "Nunito"');
      const imgs = [...document.images];
      const imgsOk = imgs.length > 0 && imgs.every((img) => img.complete && img.naturalWidth > 0);
      const videos = [...document.querySelectorAll('video')];
      const videosOk =
        videos.length === 5 &&
        videos.every((v) => v.readyState >= 2 && v.videoWidth > 0 && v.videoHeight > 0);
      return { ready, fontsOk, imgsOk, videosOk };
    });
    assert.equal(ok.ready, true);
    assert.equal(ok.fontsOk, true);
    assert.equal(ok.imgsOk, true);
    assert.equal(ok.videosOk, true);
  } finally {
    await browser.close();
    server.close();
  }
});

test('video frame seeking renders deterministically', async () => {
  const { server, port } = await startServer();
  const browser = await chromium.launch();
  try {
    const page = await browser.newPage({ viewport: { width: 1080, height: 1920 } });
    await page.goto(`http://127.0.0.1:${port}/index.html`, { waitUntil: 'load' });
    await page.evaluate(() => window.__promo.ready);
    const shot = async (t) => {
      await page.evaluate(async (time) => {
        await window.__promo.renderAt(time);
        await new Promise((resolve) => requestAnimationFrame(() => requestAnimationFrame(resolve)));
      }, t);
      return page.screenshot({ type: 'png' });
    };
    for (const t of [15.0, 20.5, 34.5]) {
      const a = await shot(t);
      const b = await shot(t);
      assert.ok(a.equals(b), `same timestamp ${t} renders identical frames`);
    }
  } finally {
    await browser.close();
    server.close();
  }
});

test('stage readiness rejects when an image fails to load', async () => {
  const { server, port } = await startServer();
  const browser = await chromium.launch();
  try {
    const page = await browser.newPage({ viewport: { width: 1080, height: 1920 } });
    await page.route('**/screens/documents.png', (route) => route.abort());
    await page.goto(`http://127.0.0.1:${port}/index.html`, { waitUntil: 'load' });
    const outcome = await page.evaluate(() =>
      window.__promo.ready.then(
        () => 'resolved',
        () => 'rejected',
      ),
    );
    assert.equal(outcome, 'rejected');
  } finally {
    await browser.close();
    server.close();
  }
});
