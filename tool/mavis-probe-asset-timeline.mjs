/** mavis-probe-asset-timeline.mjs -- frame-by-frame luma of a remote mp4 */
import { mkdirSync, writeFileSync, rmSync } from 'node:fs';
import { join, resolve } from 'node:path';
const ROOT = resolve(new URL('..', import.meta.url).pathname.replace(/^\/([A-Za-z]:)/, '$1'));
const CHROME = 'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe';
const argv = process.argv.slice(2);
const arg = (n, d) => { const i = argv.indexOf('--' + n); return i >= 0 && argv[i + 1] ? argv[i + 1] : d; };
const OUT = resolve(arg('out', join(ROOT, 'artifacts', 'qa')));
const LABEL = arg('label', 'tl');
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
const chrome = spawn(CHROME, ['--headless=new', '--remote-debugging-port=9388', '--user-data-dir=' + PROFILE, '--no-first-run', '--disable-dev-shm-usage', '--hide-scrollbars', '--mute-audio', '--autoplay-policy=no-user-gesture-required', '--window-size=900,520', 'about:blank'], { stdio: 'ignore' });
try {
  const t = await findPage(9388); const c = connect(t.webSocketDebuggerUrl); await c.ready;
  await c.send('Page.enable'); await c.send('Runtime.enable');
  const html = `<!doctype html><html><body style="margin:0;background:#000"><canvas id=cv width=480 height=270></canvas><video id=v muted crossorigin="anonymous" style="display:none" src="${URL_}"></video>
  <script>window.seek=(t)=>new Promise(res=>{const v=document.getElementById('v');v.onseeked=()=>res(1);v.currentTime=t;});</script></body></html>`;
  const dataUrl = 'data:text/html;charset=utf-8,' + encodeURIComponent(html);
  await c.send('Page.navigate', { url: dataUrl });
  await sleep(6000);
  const ev = async e => { const r = await c.send('Runtime.evaluate', { expression: e, returnByValue: true, awaitPromise: true }); return r.result?.result?.value ?? null; };
  const meta = await ev(`(()=>{const v=document.getElementById('v');return {duration:v.duration,w:v.videoWidth,h:v.videoHeight,ready:v.readyState};})()`);
  const dur = meta.duration;
  const rows = [];
  const n = 16;
  for (let i = 0; i <= n; i++) {
    const tt = Math.min(dur - 0.05, dur * i / n);
    await ev(`seek(${tt})`);
    await sleep(700);
    const luma = await ev(`(()=>{const v=document.getElementById('v');const cv=document.getElementById('cv');const x=cv.getContext('2d');x.drawImage(v,0,0,480,270);const d=x.getImageData(0,0,480,270).data;let s=0,mx=0;for(let k=0;k<d.length;k+=4){const l=0.2126*d[k]+0.7152*d[k+1]+0.0722*d[k+2];s+=l;if(l>mx)mx=l;}return {mean:+(s/(d.length/4)).toFixed(2),max:mx};})()`);
    rows.push({ t: +tt.toFixed(2), ...luma });
  }
  writeFileSync(join(OUT, LABEL + '.json'), JSON.stringify({ url: URL_, meta, rows }, null, 2));
  console.log(JSON.stringify({ meta, rows }, null, 1));
  try { c.ws.close(); } catch {}
} finally { try { chrome.kill(); } catch {} }
