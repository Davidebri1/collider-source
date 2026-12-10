/**
 * mavis-capture-market-phone.mjs
 * Phone-width (portrait) capture of a Collider web build, using the Chrome
 * DevTools Protocol directly (no puppeteer): launches the local Chrome with a
 * remote debugging port, overrides the device metrics to a real phone viewport
 * (Emulation.setDeviceMetricsOverride), serves build/web over a local port and
 * writes:
 *
 *   <out>/<label>.png        the screenshot
 *   <out>/<label>.json       the probe: platform-view rects (what the market
 *                            actually occupies on screen), the ambient <video>
 *                            state, and the semantics labels with their rects
 *
 * Usage:
 *   node tool/mavis-capture-market-phone.mjs --out artifacts/qa --label before
 *         [--width 405] [--height 874] [--query "?drawer=premium"] [--wait 12000]
 */
import { createServer } from 'node:http';
import { readFileSync, existsSync, mkdirSync, writeFileSync, statSync, rmSync } from 'node:fs';
import { join, extname, resolve } from 'node:path';

const ROOT = resolve(new URL('..', import.meta.url).pathname.replace(/^\/([A-Za-z]:)/, '$1'));
const WEB = join(ROOT, 'build', 'web');
const CHROME = process.env.CHROME_PATH ||
  'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe';

const argv = process.argv.slice(2);
const arg = (name, dflt) => {
  const i = argv.indexOf('--' + name);
  return i >= 0 && argv[i + 1] ? argv[i + 1] : dflt;
};
const OUT = resolve(arg('out', join(ROOT, 'artifacts', 'qa')));
const LABEL = arg('label', 'shot');
const W = Number(arg('width', 405));
const H = Number(arg('height', 874));
const QUERY = arg('query', '?drawer=premium');
const WAIT = Number(arg('wait', 12000));
const PORT = Number(arg('port', 9311));
const DEBUG_PORT = Number(arg('debug-port', 9333));

mkdirSync(OUT, { recursive: true });

const MIME = {
  '.html': 'text/html', '.js': 'application/javascript', '.css': 'text/css',
  '.json': 'application/json', '.png': 'image/png', '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg', '.svg': 'image/svg+xml', '.wasm': 'application/wasm',
  '.otf': 'font/otf', '.ttf': 'font/ttf', '.woff': 'font/woff',
  '.woff2': 'font/woff2', '.mp4': 'video/mp4', '.webm': 'video/webm',
  '.m4s': 'video/mp4', '.ts': 'video/mp2t', '.jsonld': 'application/json',
};

function serve(root, port) {
  const server = createServer((req, res) => {
    let path = decodeURIComponent((req.url || '/').split('?')[0]);
    if (path.startsWith('/collider-app')) path = path.slice('/collider-app'.length) || '/';
    if (path === '/') path = '/index.html';
    const file = join(root, path);
    if (!existsSync(file) || statSync(file).isDirectory()) {
      res.writeHead(404); res.end('missing'); return;
    }
    res.writeHead(200, {
      'Content-Type': MIME[extname(file)] || 'application/octet-stream',
      'Cache-Control': 'no-store',
      'Accept-Ranges': 'bytes',
    });
    res.end(readFileSync(file));
  });
  return new Promise((r) => server.listen(port, '127.0.0.1', () => r(server)));
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

function connect(wsUrl) {
  const ws = new WebSocket(wsUrl);
  let id = 0;
  const pending = new Map();
  ws.onmessage = (m) => {
    const d = JSON.parse(m.data);
    if (d.id && pending.has(d.id)) { pending.get(d.id)(d); pending.delete(d.id); }
  };
  const ready = new Promise((res, rej) => {
    ws.onopen = () => res();
    ws.onerror = () => rej(new Error('websocket failed'));
  });
  return {
    ws, ready,
    send(method, params = {}) {
      return new Promise((res, rej) => {
        const i = ++id;
        pending.set(i, res);
        ws.send(JSON.stringify({ id: i, method, params }));
        setTimeout(() => { if (pending.has(i)) { pending.delete(i); rej(new Error('timeout ' + method)); } }, 120000);
      });
    },
  };
}

async function findPage(debugPort) {
  for (let i = 0; i < 120; i++) {
    try {
      const res = await fetch('http://127.0.0.1:' + debugPort + '/json/list');
      const list = await res.json();
      const page = list.find((t) => t.type === 'page');
      if (page) return page;
    } catch {}
    await sleep(250);
  }
  throw new Error('no chrome page target');
}

// A full URL captures a deployed build (the preview); without it the local
// build/web is served on PORT.
const TARGET = arg('url', '');
const server = TARGET ? null : await serve(WEB, PORT);
const PROFILE = join(OUT, '.chrome-' + LABEL);
rmSync(PROFILE, { recursive: true, force: true });
mkdirSync(PROFILE, { recursive: true });

const { spawn } = await import('node:child_process');
const chrome = spawn(CHROME, [
  '--headless=new',
  '--remote-debugging-port=' + DEBUG_PORT,
  '--user-data-dir=' + PROFILE,
  '--no-first-run', '--no-default-browser-check',
  '--disable-dev-shm-usage', '--hide-scrollbars', '--mute-audio',
  '--autoplay-policy=no-user-gesture-required',
  '--window-size=' + W + ',' + H,
  'about:blank',
], { stdio: 'ignore' });

let report = { label: LABEL, width: W, height: H, query: QUERY };
try {
  const target = await findPage(DEBUG_PORT);
  const c = connect(target.webSocketDebuggerUrl);
  await c.ready;
  await c.send('Page.enable');
  await c.send('Runtime.enable');
  await c.send('Emulation.setDeviceMetricsOverride', {
    width: W, height: H, deviceScaleFactor: 2, mobile: true,
  });
  const url = TARGET || ('http://127.0.0.1:' + PORT + '/collider-app/' + QUERY);
  await c.send('Page.navigate', { url });
  await sleep(3000);
  // Wait for the Flutter canvas to exist and paint.
  for (let i = 0; i < 150; i++) {
    const r = await c.send('Runtime.evaluate', {
      expression: "!!(document.querySelector('flt-glass-pane')?.shadowRoot?.querySelector('canvas') || document.querySelector('canvas'))",
      returnByValue: true,
    });
    if (r.result?.result?.value) break;
    await sleep(200);
  }
  await sleep(WAIT);
  // Turn the semantics tree on so the probe can read labels and rects.
  await c.send('Runtime.evaluate', {
    expression: "document.querySelector('flt-semantics-placeholder')?.click()",
    returnByValue: true,
  });
  await sleep(1500);
  const probe = await c.send('Runtime.evaluate', {
    expression: `(() => {
      const rect = (el) => { const b = el.getBoundingClientRect(); return { x: Math.round(b.x), y: Math.round(b.y), w: Math.round(b.width), h: Math.round(b.height) }; };
      const views = [...document.querySelectorAll('flt-platform-view')].map((el) => ({ tag: el.tagName, ...rect(el) }));
      const video = document.querySelector('video');
      const labels = [];
      const walk = (root) => {
        for (const el of root.querySelectorAll('*')) {
          const lb = el.getAttribute && el.getAttribute('aria-label');
          if (lb && lb.trim()) { const b = el.getBoundingClientRect(); if (b.width > 0 && b.height > 0) labels.push({ label: lb.trim().slice(0, 60), ...rect(el) }); }
          if (el.shadowRoot) walk(el.shadowRoot);
        }
      };
      walk(document);
      return {
        viewport: { w: innerWidth, h: innerHeight, dpr: devicePixelRatio },
        platformViews: views,
        video: video ? { ...rect(video), readyState: video.readyState, currentTime: Math.round(video.currentTime * 10) / 10, paused: video.paused, src: (video.currentSrc || '').slice(-80) } : null,
        labels: labels.slice(0, 80),
      };
    })()`,
    returnByValue: true,
  });
  report.probe = probe.result?.result?.value ?? null;
  const shot = await c.send('Page.captureScreenshot', { format: 'png', captureBeyondViewport: false });
  const png = Buffer.from(shot.result.data, 'base64');
  const pngPath = join(OUT, LABEL + '.png');
  writeFileSync(pngPath, png);
  report.png = pngPath;
  report.bytes = png.length;
  writeFileSync(join(OUT, LABEL + '.json'), JSON.stringify(report, null, 2));
  console.log(JSON.stringify({ png: pngPath, bytes: png.length, probe: report.probe }, null, 2));
  try { c.ws.close(); } catch {}
} finally {
  try { chrome.kill(); } catch {}
  if (server) server.close();
}
