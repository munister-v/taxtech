// A still of the landing's night Rome without the text and the lime arcs: the app's home header is made of it.
// Usage: node --experimental-websocket web/scripts/flight-still.mjs <url> <out.png> <width> <height> [scale] [scroll 0..1]
import { spawn } from 'node:child_process';
import { mkdtempSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const [url, out, w, h, scale = '1.5', at = '0'] = process.argv.slice(2);
const port = 9500 + Math.floor(Math.random() * 300), sleep = ms => new Promise(r => setTimeout(r, ms));
const chrome = spawn('/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
  ['--headless=new', `--remote-debugging-port=${port}`, `--user-data-dir=${mkdtempSync(join(tmpdir(), 'still-'))}`, '--hide-scrollbars',
    '--use-angle=metal', '--enable-gpu', '--ignore-gpu-blocklist', `--window-size=${w},${h}`, 'about:blank'], { stdio: 'ignore' });
try {
  let page;
  for (let i = 0; i < 60 && !page; i++) { await sleep(200); try { page = (await (await fetch(`http://127.0.0.1:${port}/json`)).json()).find(t => t.type === 'page'); } catch {} }
  const ws = new WebSocket(page.webSocketDebuggerUrl);
  await new Promise(r => ws.addEventListener('open', r));
  let id = 0; const wait = new Map();
  ws.addEventListener('message', e => { const m = JSON.parse(e.data); wait.get(m.id)?.(m); wait.delete(m.id); });
  const send = (method, params = {}) => new Promise(r => { wait.set(++id, r); ws.send(JSON.stringify({ id, method, params })); });
  await send('Emulation.setDeviceMetricsOverride', { width: +w, height: +h, deviceScaleFactor: +scale, mobile: false });
  await send('Page.enable');
  await send('Page.addScriptToEvaluateOnNewDocument', { source: `
    const put = WebGL2RenderingContext.prototype.shaderSource;
    WebGL2RenderingContext.prototype.shaderSource = function (s, t) { return put.call(this, s, t.replace('vA * uArc', 'vA * 0.0 * uArc')); };
    addEventListener('DOMContentLoaded', () => document.head.insertAdjacentHTML('beforeend', '<style>header,.ld-hero-box,.ld-fly-shade,.ld-fly-roma,.ld-fly picture{display:none!important}canvas{opacity:1!important}</style>'));` });
  await send('Page.navigate', { url });
  await sleep(9000);
  if (+at) { await send('Runtime.evaluate', { expression: `(() => { const s = document.querySelector('#top'), b = s.closest('.ld') || document.scrollingElement; b.scrollTop = ${at} * (s.offsetHeight - innerHeight); })()` }); await sleep(2500); }
  const shot = await send('Page.captureScreenshot', { format: 'png' });
  writeFileSync(out, Buffer.from(shot.result.data, 'base64'));
} finally { chrome.kill(); }
