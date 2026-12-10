/** mavis-probe-card-video.mjs */
import { mkdirSync, writeFileSync, rmSync } from 'node:fs';
import { join, resolve } from 'node:path';
const ROOT = resolve(new URL('..', import.meta.url).pathname.replace(/^\/([A-Za-z]:)/, '$1'));
const CHROME = 'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe';
const argv = process.argv.slice(2);
const arg = (n, d) => { const i = argv.indexOf('--' + n); return i >= 0 && argv[i + 1] ? argv[i + 1] : d; };
const OUT = resolve(arg('out', join(ROOT, 'artifacts', 'qa')));
const LABEL = arg('label', 'card');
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
const chrome = spawn(CHROME, ['--headless=new', '--remote-debugging-port=9366', '--user-data-dir=' + PROFILE, '--no-first-run', '--disable-dev-shm-usage', '--hide-scrollbars', '--mute-audio', '--autoplay-policy=no-user-gesture-required', '--window-size=405,874', 'about:blank'], { stdio: 'ignore' });
const report = { url: URL_ };
try {
  const t = await findPage(9366); const c = connect(t.webSocketDebuggerUrl); await c.ready;
  await c.send('Page.enable'); await c.send('Runtime.enable');
  await c.send('Emulation.setDeviceMetricsOverride', { width: 405, height: 874, deviceScaleFactor: 2, mobile: true });
  await c.send('Page.navigate', { url: URL_ });
  await sleep(12000);
  const ev = async expr => { const r = await c.send('Runtime.evaluate', { expression: expr, returnByValue: true, awaitPromise: true }); return r.result?.result?.value ?? null; };
  const shot = async name => { const s = await c.send('Page.captureScreenshot', { format: 'png' }); const p = join(OUT, LABEL + '-' + name + '.png'); writeFileSync(p, Buffer.from(s.result.data, 'base64')); return p; };
  report.dom = await ev(`(() => {
    const r = el => { const b = el.getBoundingClientRect(); return [Math.round(b.x), Math.round(b.y), Math.round(b.width), Math.round(b.height)]; };
    const host = document.querySelector('flt-scene-host');
    const kids = host ? [...host.children].map(c => { const cs = getComputedStyle(c); return { tag: c.tagName, z: cs.zIndex, pos: cs.position, order: cs.order, op: cs.opacity, bg: cs.backgroundColor, rect: r(c) }; }) : [];
    const pv = [...document.querySelectorAll('flt-platform-view')].map(v => ({ rect: r(v), z: getComputedStyle(v).zIndex, parent: v.parentElement ? v.parentElement.tagName : null, kids: [...v.children].map(k => k.tagName) }));
    const pts = [[200,150],[200,250],[200,350],[200,450],[200,500],[20,300],[20,700]];
    const eip = pts.map(([x,y]) => { const e = document.elementFromPoint(x,y); return { pt: [x,y], tag: e ? e.tagName : null, cls: e ? (e.className && e.className.baseVal !== undefined ? e.className.baseVal : e.className || '') : null }; });
    const vid = [...document.querySelectorAll('video')].map(v => ({ rect: r(v), fit: getComputedStyle(v).objectFit, t: v.currentTime, paused: v.paused, vw: v.videoWidth, vh: v.videoHeight }));
    return { kids, pv, eip, vid, glassPaneKids: [...document.querySelector('flt-glass-pane').children].map(c => c.tagName + ' z=' + getComputedStyle(c).zIndex + ' pos=' + getComputedStyle(c).position) };
  })()`);
  report.shots = [];
  report.shots.push({ name: 'base', png: await shot('base') });
  // hide ONLY the centre-card video (largest cover-fit one)
  await ev(`(() => { const vs=[...document.querySelectorAll('video')].filter(v=>getComputedStyle(v).objectFit==='cover'); vs.sort((a,b)=>b.getBoundingClientRect().width-a.getBoundingClientRect().width); const v=vs[0]; v.dataset.hidden='1'; v.style.setProperty('display','none','important'); return 1; })()`);
  await sleep(1500);
  report.shots.push({ name: 'novideo', png: await shot('novideo') });
  // restore + hide all videos
  await ev(`(() => { document.querySelectorAll('video').forEach(v=>v.style.setProperty('display','none','important')); return 1; })()`);
  await sleep(1500);
  report.shots.push({ name: 'novids', png: await shot('novids') });
  writeFileSync(join(OUT, LABEL + '.json'), JSON.stringify(report, null, 2));
  console.log(JSON.stringify(report, null, 2).slice(0, 6000));
  try { c.ws.close(); } catch {}
} finally { try { chrome.kill(); } catch {} }
