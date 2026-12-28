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
      res.writeHead(200, { 'Content-Type': MIME[path.extname(file)] ?? 'application/octet-stream' });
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
      return { ready, fontsOk, imgsOk };
    });
    assert.equal(ok.ready, true);
    assert.equal(ok.fontsOk, true);
    assert.equal(ok.imgsOk, true);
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
    await page.route('**/screens/journey.png', (route) => route.abort());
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
