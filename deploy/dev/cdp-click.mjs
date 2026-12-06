// Does a real click reach the app? Rendering is not interactivity.
// Click the wizard's 开始 button via CDP Input.dispatchMouseEvent (a real event, not
// element.click(), which would bypass the canvas hit-testing the app uses).
import { spawn } from 'node:child_process';
import { writeFileSync, mkdirSync } from 'node:fs';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const PORT = 9366;
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));

const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1680,1050','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/profile23','about:blank'], { stdio: 'ignore' });
let dev = null;
for (let i = 0; i < 80; i++) { await sleep(500);
  try { const j = await (await fetch('http://127.0.0.1:' + PORT + '/json/version')).json();
        if (j.webSocketDebuggerUrl) { dev = j; break; } } catch {} }
if (!dev) { chrome.kill(); process.exit(1); }

const tab = await (await fetch('http://127.0.0.1:' + PORT + '/json/new?about:blank', { method: 'PUT' })).json();
const ws = new WebSocket(tab.webSocketDebuggerUrl);
await new Promise(r => ws.onopen = r);
let id = 0; const pend = new Map();
ws.onmessage = e => { const m = JSON.parse(e.data); if (m.id && pend.has(m.id)) { const f = pend.get(m.id); pend.delete(m.id); f(m); } };
const send = (m, p = {}, ms = 30000) => new Promise(res => { const i = ++id;
  const t = setTimeout(() => { pend.delete(i); res(null); }, ms);
  pend.set(i, r => { clearTimeout(t); res(r); });
  try { ws.send(JSON.stringify({ id: i, method: m, params: p })); } catch { clearTimeout(t); res(null); } });
await send('Runtime.enable'); await send('Page.enable');

console.log('goto');
send('Page.navigate', { url: 'https://192.168.100.211:8140/' });
await sleep(20000);

// find the 开始 button inside the wizard iframe, then click its real coordinates
const find = `(() => {
  var f = document.querySelector('iframe[data-wxwv]');
  if (!f) return JSON.stringify({ err: 'no iframe' });
  var r = f.getBoundingClientRect();
  try {
    var d = f.contentDocument;
    var btns = Array.from(d.querySelectorAll('button, a, div')).filter(function (e) {
      return (e.textContent || '').trim() === '开始';
    });
    if (!btns.length) return JSON.stringify({ err: 'no 开始 button', rect: [r.x, r.y, r.width, r.height] });
    var b = btns[0].getBoundingClientRect();
    return JSON.stringify({ x: Math.round(r.x + b.x + b.width / 2),
                            y: Math.round(r.y + b.y + b.height / 2),
                            r: [r.x, r.y, r.width, r.height] });
  } catch (e) { return JSON.stringify({ err: 'cross-origin: ' + e.message.slice(0, 80),
                                        rect: [r.x, r.y, r.width, r.height] }); }
})()`;
const f = await send('Runtime.evaluate', { expression: find, returnByValue: true }, 20000);
const pos = JSON.parse(f?.result?.result?.value || '{}');
console.log('button position:', JSON.stringify(pos));

if (pos.x) {
  for (const type of ['mousePressed', 'mouseReleased']) {
    await send('Input.dispatchMouseEvent', { type, x: pos.x, y: pos.y, button: 'left', clickCount: 1 }, 10000);
    await sleep(120);
  }
  console.log('clicked at', pos.x, pos.y);
  await sleep(3000);
} else {
  console.log('could not locate the button; trying a centre click on the iframe');
  if (pos.rect) {
    const cx = Math.round(pos.rect[0] + pos.rect[2] / 2);
    const cy = Math.round(pos.rect[1] + pos.rect[3] / 2);
    for (const type of ['mousePressed', 'mouseReleased']) {
      await send('Input.dispatchMouseEvent', { type, x: cx, y: cy, button: 'left', clickCount: 1 }, 10000);
      await sleep(120);
    }
    console.log('clicked centre', cx, cy);
    await sleep(3000);
  }
}

const after = await send('Runtime.evaluate', { expression:
  "JSON.stringify({iframes:document.querySelectorAll('iframe[data-wxwv]').length, visible:Array.from(document.querySelectorAll('iframe[data-wxwv]')).map(f=>f.style.display)})",
  returnByValue: true }, 15000);
console.log('after click:', after?.result?.result?.value || '?');

const shot = await send('Page.captureScreenshot', { format: 'png' }, 25000);
if (shot?.result?.data) { writeFileSync(OUT + '/after-click.png', Buffer.from(shot.result.data, 'base64')); console.log('shot after-click.png'); }
ws.close(); chrome.kill(); await sleep(300); process.exit(0);
