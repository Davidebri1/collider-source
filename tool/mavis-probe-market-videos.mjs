/**
 * mavis-probe-market-videos.mjs
 * Phone-width (405x874) probe of a Collider web build: every <video> in the
 * page, sampled over time (is it playing? is it dimmed? where is it?), plus
 * the market ambient renderer's own debug state, plus a screenshot per sample.
 *
 * Usage:
 *   node tool/mavis-probe-market-videos.mjs --url "https://x/?drawer=premium" --out artifacts/qa --label before
 *   node tool/mavis-probe-market-videos.mjs --out artifacts/qa --label local   (serves build/web)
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
const LABEL = arg('label', 'probe');
const W = Number(arg('width', 405));
const H = Number(arg('height', 874));
const QUERY = arg('query', '?drawer=premium');
const SAMPLES = Number(arg('samples', 5));
const EVERY = Number(arg('every', 2500));
const SETTLE = Number(arg('settle', 9000));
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
    if (!existsSync(file) || statSync(file).isDirectory()) { res.writeHead(404); res.end('missing'); return; }
    res.writeHead(200, {
      'Content-Type': MIME[extname(file)] || 'application/octet-stream',
      'Cache-Control': 'no-store', 'Accept-Ranges': 'bytes',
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

const report = { label: LABEL, width: W, height: H, url: TARGET || ('http://127.0.0.1:' + PORT + '/collider-app/' + QUERY), samples: [] };
try {
  const target = await findPage(DEBUG_PORT);
  const c = connect(target.webSocketDebuggerUrl);
  await c.ready;
  await c.send('Page.enable');
  await c.send('Runtime.enable');
  await c.send('Emulation.setDeviceMetricsOverride', {
    width: W, height: H, deviceScaleFactor: 2, mobile: true,
  });
  await c.send('Page.navigate', { url: report.url });
  await sleep(3000);
  for (let i = 0; i < 150; i++) {
    const r = await c.send('Runtime.evaluate', {
      expression: "!!(document.querySelector('flt-glass-pane')?.shadowRoot?.querySelector('canvas') || document.querySelector('canvas'))",
      returnByValue: true,
    });
    if (r.result?.result?.value) break;
    await sleep(200);
  }
  await sleep(SETTLE);
  // Semantics on, so the identity block's rect can be read.
  await c.send('Runtime.evaluate', {
    expression: "document.querySelector('flt-semantics-placeholder')?.click()", returnByValue: true,
  });
  await sleep(1500);

  const probeExpr = `(() => {
    const rect = (el) => { const b = el.getBoundingClientRect(); return { x: Math.round(b.x), y: Math.round(b.y), w: Math.round(b.width), h: Math.round(b.height) }; };
    const videos = [...document.querySelectorAll('video')].map((v, i) => {
      const cs = getComputedStyle(v);
      return {
        i, ...rect(v),
        src: (v.currentSrc || v.src || '').slice(-90),
        readyState: v.readyState, paused: v.paused, muted: v.muted,
        currentTime: Math.round((v.currentTime || 0) * 100) / 100,
        duration: Math.round((v.duration || 0) * 100) / 100,
        error: v.error ? (v.error.code + ':' + v.error.message) : null,
        cssOpacity: cs.opacity, cssFilter: cs.filter, cssObjectFit: cs.objectFit,
        parentOpacity: v.parentElement ? getComputedStyle(v.parentElement).opacity : null,
      };
    });
    const views = [...document.querySelectorAll('flt-platform-view')].map((el) => ({ tag: el.tagName, ...rect(el) }));
    const labels = [];
    const walk = (root) => {
      for (const el of root.querySelectorAll('*')) {
        const lb = el.getAttribute && el.getAttribute('aria-label');
        if (lb && lb.trim()) { const b = el.getBoundingClientRect(); if (b.width > 0 && b.height > 0) labels.push({ label: lb.trim().slice(0, 70), ...rect(el) }); }
        if (el.shadowRoot) walk(el.shadowRoot);
      }
    };
    walk(document);
    let ambient = null;
    try { if (window.__colliderAmbient) ambient = 'factory-present'; } catch (e) {}
    return { t: Date.now(), viewport: { w: innerWidth, h: innerHeight, dpr: devicePixelRatio }, videos, platformViews: views, labels: labels.slice(0, 120), ambient };
  })()`;

  for (let s = 0; s < SAMPLES; s++) {
    const probe = await c.send('Runtime.evaluate', { expression: probeExpr, returnByValue: true });
    const value = probe.result?.result?.value ?? null;
    const shot = await c.send('Page.captureScreenshot', { format: 'png', captureBeyondViewport: false });
    const png = Buffer.from(shot.result.data, 'base64');
    const p = join(OUT, LABEL + '-s' + s + '.png');
    writeFileSync(p, png);
    report.samples.push({ index: s, png: p, bytes: png.length, probe: value });
    console.log('sample ' + s + ' -> ' + p);
    if (s < SAMPLES - 1) await sleep(EVERY);
  }
  writeFileSync(join(OUT, LABEL + '.json'), JSON.stringify(report, null, 2));
  console.log(JSON.stringify(report.samples.map((s) => ({
    i: s.index, png: s.png,
    videos: (s.probe?.videos || []).map((v) => ({ i: v.i, paused: v.paused, t: v.currentTime, rs: v.readyState, op: v.cssOpacity, filter: v.cssFilter, rect: [v.x, v.y, v.w, v.h], err: v.error })),
  })), null, 2));
  try { c.ws.close(); } catch {}
} finally {
  try { chrome.kill(); } catch {}
  if (server) server.close();
}
