// Enumerate EVERY iframe with its rect, find the wide one (the wizard), locate 开始 in
// it, and click at real viewport coordinates.
import { spawn } from 'node:child_process';
import { writeFileSync, mkdirSync } from 'node:fs';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const PORT = 9368;
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));

const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1680,1050','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/profile24','about:blank'], { stdio: 'ignore' });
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

const list = `(() => {
  return JSON.stringify(Array.from(document.querySelectorAll('iframe[data-wxwv]')).map(function (f) {
    var r = f.getBoundingClientRect();
    var has = 'no';
    try { var d = f.contentDocument;
      if (d && (d.body.innerText || '').indexOf('欢迎使用') >= 0) has = 'wizard';
    } catch (e) { has = 'cross-origin'; }
    return { id: f.dataset.wxwv, x: Math.round(r.x), y: Math.round(r.y),
             w: Math.round(r.width), h: Math.round(r.height),
             disp: f.style.display, content: has };
  }));
})()`;
const lr = await send('Runtime.evaluate', { expression: list, returnByValue: true }, 20000);
const frames = JSON.parse(lr?.result?.result?.value || '[]');
console.log('=== IFRAMES ===');
frames.forEach(f => console.log('  ' + JSON.stringify(f)));

const wizard = frames.find(f => f.content === 'wizard') || frames.find(f => f.w > 500 && f.disp !== 'none');
console.log('wizard candidate:', JSON.stringify(wizard));

if (wizard) {
  const probe = `(() => {
    var f = Array.from(document.querySelectorAll('iframe[data-wxwv]')).find(function (x) { return x.dataset.wxwv === '${wizard.id}'; });
    if (!f) return JSON.stringify({err:'gone'});
    var r = f.getBoundingClientRect();
    var d = f.contentDocument;
    var all = Array.from(d.querySelectorAll('*')).filter(function (e) {
      return (e.children.length === 0) && (e.textContent || '').trim() === '开始';
    });
    if (!all.length) return JSON.stringify({err:'no 开始', texts: (d.body.innerText||'').slice(0,120)});
    var b = all[0].getBoundingClientRect();
    return JSON.stringify({ x: Math.round(r.x + b.x + b.width/2), y: Math.round(r.y + b.y + b.height/2) });
  })()`;
  const pr = await send('Runtime.evaluate', { expression: probe, returnByValue: true }, 20000);
  const pos = JSON.parse(pr?.result?.result?.value || '{}');
  console.log('button:', JSON.stringify(pos));
  if (pos.x) {
    for (const type of ['mouseMoved','mousePressed','mouseReleased']) {
      await send('Input.dispatchMouseEvent', { type, x: pos.x, y: pos.y, button: 'left', clickCount: 1 }, 10000);
      await sleep(150);
    }
    console.log('clicked', pos.x, pos.y);
    await sleep(4000);
  }
}

const shot = await send('Page.captureScreenshot', { format: 'png' }, 25000);
if (shot?.result?.data) { writeFileSync(OUT + '/after-click2.png', Buffer.from(shot.result.data, 'base64')); console.log('shot after-click2.png'); }
ws.close(); chrome.kill(); await sleep(300); process.exit(0);
