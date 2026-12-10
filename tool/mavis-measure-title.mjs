// One-off: measure the left edge of the title text in a capture (canvas pixel scan).
import { spawn } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';
import { resolve } from 'node:path';

const CHROME = 'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe';
const file = resolve(process.argv[2]);
const bandFrom = Number(process.argv[3]); // device px, top of the band
const bandTo = Number(process.argv[4]);   // device px, bottom of the band
const DEBUG = 9344;

const chrome = spawn(CHROME, ['--headless=new', '--remote-debugging-port=' + DEBUG,
  '--user-data-dir=' + resolve('.chrome-measure'), '--no-first-run', '--disable-gpu', 'about:blank'], { stdio: 'ignore' });
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let target;
for (let i = 0; i < 80; i++) {
  try {
    const l = await (await fetch('http://127.0.0.1:' + DEBUG + '/json/list')).json();
    target = l.find((t) => t.type === 'page'); if (target) break;
  } catch {}
  await sleep(250);
}
const ws = new WebSocket(target.webSocketDebuggerUrl);
let id = 0; const pending = new Map();
ws.onmessage = (m) => { const d = JSON.parse(m.data); if (d.id && pending.has(d.id)) { pending.get(d.id)(d); pending.delete(d.id); } };
await new Promise((res, rej) => { ws.onopen = () => res(); ws.onerror = () => rej(new Error('ws')); });
const send = (method, params = {}) => new Promise((res) => { const i = ++id; pending.set(i, res); ws.send(JSON.stringify({ id: i, method, params })); });
const b64 = readFileSync(file).toString('base64');
const expr = `(() => {
  const img = new Image();
  return new Promise((resolve) => {
    img.onload = () => {
      const c = document.createElement('canvas');
      c.width = img.width; c.height = img.height;
      const g = c.getContext('2d');
      g.drawImage(img, 0, 0);
      const d = g.getImageData(0, ${bandFrom}, img.width, ${bandTo - bandFrom}).data;
      let minX = -1, maxX = -1, count = 0;
      for (let y = 0; y < ${bandTo - bandFrom}; y++) {
        for (let x = 0; x < img.width; x++) {
          const i = (y * img.width + x) * 4;
          const lum = 0.2126 * d[i] + 0.7152 * d[i + 1] + 0.0722 * d[i + 2];
          if (lum > 150) { count++; if (minX < 0 || x < minX) minX = x; if (x > maxX) maxX = x; }
        }
      }
      resolve({ width: img.width, height: img.height, minX, maxX, litPixels: count });
    };
    img.src = 'data:image/png;base64,${b64}';
  });
})()`;
const r = await send('Runtime.evaluate', { expression: expr, awaitPromise: true, returnByValue: true });
console.log(JSON.stringify(r.result?.result?.value ?? r.result, null, 2));
try { ws.close(); } catch {}
chrome.kill();
process.exit(0);
