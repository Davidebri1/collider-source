/** mavis-probe-asset-frames.mjs -- screenshot frames of a remote mp4 */
import { mkdirSync, writeFileSync, rmSync } from 'node:fs';
import { join, resolve } from 'node:path';
const ROOT = resolve(new URL('..', import.meta.url).pathname.replace(/^\/([A-Za-z]:)/, '$1'));
const CHROME = 'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe';
const argv = process.argv.slice(2);
const arg = (n, d) => { const i = argv.indexOf('--' + n); return i >= 0 && argv[i + 1] ? argv[i + 1] : d; };
const OUT = resolve(arg('out', join(ROOT, 'artifacts', 'qa')));
const LABEL = arg('label', 'asset');
const URL_ = arg('url', 'https://collider-media.ebridavid.workers.dev/tier-2/videos/drifting-through-the-pine-valley.mp4');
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
const chrome = spawn(CHROME, ['--headless=new', '--remote-debugging-port=9377', '--user-data-dir=' + PROFILE, '--no-first-run', '--disable-dev-shm-usage', '--hide-scrollbars', '--mute-audio', '--autoplay-policy=no-user-gesture-required', '--window-size=900,520', 'about:blank'], { stdio: 'ignore' });
try {
  const t = await findPage(9377); const c = connect(t.webSocketDebuggerUrl); await c.ready;
  await c.send('Page.enable'); await c.send('Runtime.enable');
  const html = `<!doctype html><html><body style="margin:0;background:#000">
  <video id=v style="width:900px;height:506px;object-fit:contain" muted crossorigin="anonymous" src="${URL_}"></video>
  <script>const v=document.getElementById('v');v.addEventListener('loadeddata',()=>{v.currentTime=Number(new URLSearchParams(location.search).get('t')||0);});</script></body></html>`;
  const dataUrl = 'data:text/html;charset=utf-8,' + encodeURIComponent(html);
  for (const tsec of [0.5, 4, 8, 12]) {
    await c.send('Page.navigate', { url: dataUrl + '?t=' + tsec });
    await sleep(4000);
    await c.send('Runtime.evaluate', { expression: `(()=>{const v=document.getElementById('v'); if(v){v.currentTime=${tsec}; v.pause();} return 1;})()`, returnByValue: true });
    await sleep(1500);
    const s = await c.send('Page.captureScreenshot', { format: 'png' });
    const p = join(OUT, LABEL + '-t' + String(tsec).replace('.', '_') + '.png');
    writeFileSync(p, Buffer.from(s.result.data, 'base64'));
    console.log(p);
  }
  try { c.ws.close(); } catch {}
} finally { try { chrome.kill(); } catch {} }
