/** mavis-probe-ambient-visibility.mjs */
import { createServer } from 'node:http';
import { readFileSync, existsSync, mkdirSync, writeFileSync, statSync, rmSync } from 'node:fs';
import { join, extname, resolve } from 'node:path';
const ROOT = resolve(new URL('..', import.meta.url).pathname.replace(/^\/([A-Za-z]:)/, '$1'));
const WEB = join(ROOT, 'build', 'web');
const CHROME = 'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe';
const argv = process.argv.slice(2);
const arg = (n, d) => { const i = argv.indexOf('--' + n); return i >= 0 && argv[i + 1] ? argv[i + 1] : d; };
const OUT = resolve(arg('out', join(ROOT, 'artifacts', 'qa')));
const LABEL = arg('label', 'ambient');
const W = 405, H = 874;
const TARGET = arg('url', '');
const PORT = Number(arg('port', 9322));
const MIME = { '.html': 'text/html', '.js': 'application/javascript', '.css': 'text/css', '.json': 'application/json', '.png': 'image/png', '.jpg': 'image/jpeg', '.jpeg': 'image/jpeg', '.svg': 'image/svg+xml', '.wasm': 'application/wasm', '.otf': 'font/otf', '.ttf': 'font/ttf', '.woff': 'font/woff', '.woff2': 'font/woff2', '.mp4': 'video/mp4', '.webm': 'video/webm', '.m4s': 'video/mp4', '.jsonld': 'application/ld+json' };
function serve(root, port) {
  const server = createServer((req, res) => {
    let path = decodeURIComponent((req.url || '/').split('?')[0]);
    if (path.startsWith('/collider-app')) path = path.slice('/collider-app'.length) || '/';
    if (path === '/') path = '/index.html';
    const file = join(root, path);
    if (!existsSync(file) || statSync(file).isDirectory()) { res.writeHead(404); res.end('missing'); return; }
    res.writeHead(200, { 'Content-Type': MIME[extname(file)] || 'application/octet-stream', 'Cache-Control': 'no-store', 'Accept-Ranges': 'bytes' });
    res.end(readFileSync(file));
  });
  return new Promise((r) => server.listen(port, '127.0.0.1', () => r(server)));
}
const URL_ = TARGET || ('http://127.0.0.1:' + PORT + '/?drawer=premium');
mkdirSync(OUT, { recursive: true });
const sleep = (ms) => new Promise(r => setTimeout(r, ms));
function connect(u) { const ws = new WebSocket(u); let id = 0; const p = new Map();
  ws.onmessage = m => { const d = JSON.parse(m.data); if (d.id && p.has(d.id)) { p.get(d.id)(d); p.delete(d.id); } };
  const ready = new Promise((res, rej) => { ws.onopen = () => res(); ws.onerror = () => rej(new Error('ws')); });
  return { ws, ready, send(m, q = {}) { return new Promise((res, rej) => { const i = ++id; p.set(i, res); ws.send(JSON.stringify({ id: i, method: m, params: q })); setTimeout(() => { if (p.has(i)) { p.delete(i); rej(new Error('timeout ' + m)); } }, 120000); }); } }; }
async function findPage(dp) { for (let i = 0; i < 120; i++) { try { const l = await (await fetch('http://127.0.0.1:' + dp + '/json/list')).json(); const p = l.find(t => t.type === 'page'); if (p) return p; } catch {} await sleep(250); } throw new Error('no page'); }
const PROFILE = join(OUT, '.chrome-' + LABEL);
rmSync(PROFILE, { recursive: true, force: true }); mkdirSync(PROFILE, { recursive: true });
const { spawn } = await import('node:child_process');
const server = TARGET ? null : await serve(WEB, PORT);
const chrome = spawn(CHROME, ['--headless=new', '--remote-debugging-port=9355', '--user-data-dir=' + PROFILE, '--no-first-run', '--disable-dev-shm-usage', '--hide-scrollbars', '--mute-audio', '--autoplay-policy=no-user-gesture-required', '--window-size=' + W + ',' + H, 'about:blank'], { stdio: 'ignore' });
const report = { url: URL_, steps: [] };
try {
  const t = await findPage(9355); const c = connect(t.webSocketDebuggerUrl); await c.ready;
  await c.send('Page.enable'); await c.send('Runtime.enable');
  await c.send('Emulation.setDeviceMetricsOverride', { width: W, height: H, deviceScaleFactor: 2, mobile: true });
  await c.send('Page.navigate', { url: URL_ });
  await sleep(12000);
  const ev = async (expr) => { const r = await c.send('Runtime.evaluate', { expression: expr, returnByValue: true, awaitPromise: true }); return r.result?.result?.value ?? r.result?.exceptionDetails ?? null; };
  const shot = async (name) => { const s = await c.send('Page.captureScreenshot', { format: 'png' }); const p = join(OUT, LABEL + '-' + name + '.png'); writeFileSync(p, Buffer.from(s.result.data, 'base64')); return p; };
  // identify ambient video + ancestor chain
  const chain = await ev(`(() => {
    const rect = el => { const b = el.getBoundingClientRect(); return { x: Math.round(b.x), y: Math.round(b.y), w: Math.round(b.width), h: Math.round(b.height) }; };
    const vs = [...document.querySelectorAll('video')];
    const amb = vs.find(v => getComputedStyle(v).objectFit === 'contain');
    if (!amb) return { found: false, count: vs.length };
    const out = []; let el = amb;
    while (el && el !== document.documentElement) {
      const cs = getComputedStyle(el);
      out.push({ tag: el.tagName, id: el.id || null, cls: (el.className && el.className.baseVal !== undefined ? el.className.baseVal : el.className || '') + '', pos: cs.position, z: cs.zIndex, op: cs.opacity, vis: cs.visibility, disp: cs.display, filter: cs.filter, bg: cs.backgroundColor, mix: cs.mixBlendMode, rect: rect(el), parent: el.parentElement ? el.parentElement.tagName + (el.parentElement.className ? '.' + el.parentElement.className : '') : null });
      el = el.parentElement;
    }
    return { found: true, video: { src: (amb.currentSrc||'').slice(-60), op: getComputedStyle(amb).opacity, filter: getComputedStyle(amb).filter, rect: rect(amb), paused: amb.paused, t: amb.currentTime } };
  })()`);
  report.chain = chain;
  report.steps.push({ name: 'base', png: await shot('base') });
  // mutation A: strip every filter/opacity on the ambient video and its ancestors
  const mut = await ev(`(() => {
    const amb = [...document.querySelectorAll('video')].find(v => getComputedStyle(v).objectFit === 'contain');
    if (!amb) return 'no ambient';
    amb.style.setProperty('filter', 'none', 'important');
    amb.style.setProperty('opacity', '1', 'important');
    let el = amb.parentElement;
    while (el && el !== document.documentElement) {
      el.style.setProperty('opacity', '1', 'important');
      el.style.setProperty('filter', 'none', 'important');
      el = el.parentElement;
    }
    return 'mutated';
  })()`);
  report.mutate = mut;
  await sleep(4000);
  report.steps.push({ name: 'unstyled', png: await shot('unstyled') });
  // mutation B: hide the ambient entirely to see what the backdrop is
  await ev(`(() => { const amb = [...document.querySelectorAll('video')].find(v => getComputedStyle(v).objectFit === 'contain'); if (amb) amb.style.setProperty('display','none','important'); return 1; })()`);
  await sleep(2500);
  report.steps.push({ name: 'hidden', png: await shot('hidden') });
  writeFileSync(join(OUT, LABEL + '.json'), JSON.stringify(report, null, 2));
  console.log(JSON.stringify(report, null, 2).slice(0, 4000));
  try { c.ws.close(); } catch {}
} finally { try { chrome.kill(); } catch {} if (server) server.close(); }
