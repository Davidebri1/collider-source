/** mavis-probe-resume.mjs -- does the player take playback back when the browser takes it away? */
import { mkdirSync, writeFileSync, rmSync } from 'node:fs';
import { join, resolve } from 'node:path';
const ROOT = resolve(new URL('..', import.meta.url).pathname.replace(/^\/([A-Za-z]:)/, '$1'));
const CHROME = 'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe';
const argv = process.argv.slice(2);
const arg = (n, d) => { const i = argv.indexOf('--' + n); return i >= 0 && argv[i + 1] ? argv[i + 1] : d; };
const OUT = resolve(arg('out', join(ROOT, 'artifacts', 'qa')));
const LABEL = arg('label', 'resume');
const URL_ = arg('url', 'https://collider-build-source-main.pages.dev/?drawer=premium');
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));
function connect(u) { const ws = new WebSocket(u); let id = 0; const p = new Map();
  ws.onmessage = m => { const d = JSON.parse(m.data); if (d.id && p.has(d.id)) { p.get(d.id)(d); p.delete(d.id); } };
  const ready = new Promise((res, rej) => { ws.onopen = () => res(); ws.onerror = () => rej(new Error('ws')); });
  return { ws, ready, send(m, q = {}) { return new Promise((res, rej) => { const i = ++id; p.set(i, res); ws.send(JSON.stringify({ id: i, method: m, params: q })); setTimeout(() => { if (p.has(i)) { p.delete(i); rej(new Error('timeout ' + m)); } }, 120000); }); } }; }
async function findPage(dp) { for (let i = 0; i < 120; i++) { try { const l = await (await fetch('http://127.0.0.1:' + dp + '/json/list')).json(); const p = l.find(t => t.type === 'page'); if (p) return p; } catch {} await sleep(250); } throw new Error('no page'); }
const PROFILE = join(OUT, '.chrome-' + LABEL);
rmSync(PROFILE, { recursive: true, force: true }); mkdirSync(PROFILE, { recursive: true });
const { spawn } = await import('node:child_process');
const chrome = spawn(CHROME, ['--headless=new', '--remote-debugging-port=9357', '--user-data-dir=' + PROFILE, '--no-first-run', '--disable-dev-shm-usage', '--hide-scrollbars', '--mute-audio', '--autoplay-policy=no-user-gesture-required', '--window-size=405,874', 'about:blank'], { stdio: 'ignore' });
const report = { url: URL_ };
try {
  const t = await findPage(9357); const c = connect(t.webSocketDebuggerUrl); await c.ready;
  await c.send('Page.enable'); await c.send('Runtime.enable');
  await c.send('Emulation.setDeviceMetricsOverride', { width: 405, height: 874, deviceScaleFactor: 2, mobile: true });
  await c.send('Page.navigate', { url: URL_ });
  await sleep(14000);
  const ev = async e => { const r = await c.send('Runtime.evaluate', { expression: e, returnByValue: true, awaitPromise: true }); return r.result?.result?.value ?? null; };
  const state = () => ev(`(() => [...document.querySelectorAll('video')].map((v, i) => ({ i, paused: v.paused, t: Math.round(v.currentTime * 100) / 100, fit: getComputedStyle(v).objectFit })))()`);
  report.before = await state();
  // The browser takes playback away: pause every video, the way a hidden tab does.
  report.pausedByBrowser = await ev(`(() => { const vs = [...document.querySelectorAll('video')]; vs.forEach(v => v.pause()); return vs.length; })()`);
  await sleep(1000);
  report.afterPause = await state();
  await sleep(4000);
  report.after4s = await state();
  await sleep(4000);
  report.after8s = await state();
  writeFileSync(join(OUT, LABEL + '.json'), JSON.stringify(report, null, 2));
  console.log(JSON.stringify(report, null, 1));
  try { c.ws.close(); } catch {}
} finally { try { chrome.kill(); } catch {} }
