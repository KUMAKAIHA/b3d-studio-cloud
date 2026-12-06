// Is the app actually interactive, or just rendering a picture?
// A wasm GUI that paints 37 canvases but ignores clicks would look fine in a
// screenshot and be useless. Check the pieces a user touches.
import { spawn } from 'node:child_process';
import { writeFileSync, mkdirSync } from 'node:fs';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const PORT = 9364;
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));

const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1680,1050','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/profile22','about:blank'], { stdio: 'ignore' });
let dev = null;
for (let i = 0; i < 80; i++) { await sleep(500);
  try { const j = await (await fetch('http://127.0.0.1:' + PORT + '/json/version')).json();
        if (j.webSocketDebuggerUrl) { dev = j; break; } } catch {} }
if (!dev) { chrome.kill(); process.exit(1); }

const tab = await (await fetch('http://127.0.0.1:' + PORT + '/json/new?about:blank', { method: 'PUT' })).json();
const ws = new WebSocket(tab.webSocketDebuggerUrl);
await new Promise(r => ws.onopen = r);
let id = 0; const pend = new Map(); const errs = [];
ws.onmessage = e => {
  const m = JSON.parse(e.data);
  if (m.id && pend.has(m.id)) { const f = pend.get(m.id); pend.delete(m.id); f(m); return; }
  if (m.method === 'Runtime.exceptionThrown') {
    const d = m.params.exceptionDetails;
    errs.push((d.text || '') + ' ' + (d.exception?.description || '').slice(0, 120));
  }
};
const send = (m, p = {}, ms = 30000) => new Promise(res => { const i = ++id;
  const t = setTimeout(() => { pend.delete(i); res(null); }, ms);
  pend.set(i, r => { clearTimeout(t); res(r); });
  try { ws.send(JSON.stringify({ id: i, method: m, params: p })); } catch { clearTimeout(t); res(null); } });
await send('Runtime.enable'); await send('Page.enable');

console.log('goto');
send('Page.navigate', { url: 'https://192.168.100.211:8140/' });
await sleep(20000);

const probe = `(() => {
  var o = {};
  o.canvases = document.querySelectorAll('canvas').length;
  // is anything clickable at all
  var c = document.querySelector('canvas');
  o.canvasHasHandlers = !!(c && (c.onmousedown || c.parentElement && c.parentElement.onmousedown));
  // the app's own window list
  var wins = Array.from(document.querySelectorAll('[id^=window-]')).filter(d => d.id !== 'window-container');
  o.windowDivs = wins.map(w => w.id).slice(0, 10);
  // text the user can read (menu names etc.)
  var t = (document.body.innerText || '').replace(/\s+/g, ' ').trim();
  o.textLen = t.length;
  o.textSample = t.slice(0, 200);
  // a click at the plate centre should not throw
  var x = Math.floor(window.innerWidth / 2), y = Math.floor(window.innerHeight / 2);
  var el = document.elementFromPoint(x, y);
  o.centreElement = el ? (el.tagName + (el.id ? '#' + el.id : '')) : 'none';
  // is the app reporting itself interactive
  o.hasModule = typeof Module !== 'undefined';
  o.wxRunning = (typeof Module !== 'undefined' && typeof Module.wxRunning === 'function') ? Module.wxRunning() : 'n/a';
  return JSON.stringify(o);
})()`;
const r = await send('Runtime.evaluate', { expression: probe, returnByValue: true }, 25000);
console.log('=== UI DEPTH ===');
console.log(r?.result?.result?.value || JSON.stringify(r?.result || {}).slice(0, 500));
console.log('=== JS EXCEPTIONS DURING LOAD ===');
console.log(errs.length ? errs.slice(0, 6).join('\n') : '  none');
const shot = await send('Page.captureScreenshot', { format: 'png' }, 25000);
if (shot?.result?.data) { writeFileSync(OUT + '/ui-depth.png', Buffer.from(shot.result.data, 'base64')); console.log('shot ui-depth.png'); }
ws.close(); chrome.kill(); await sleep(300); process.exit(0);
