// Is the webview infrastructure (page divs, wxwv helpers) actually present in the
// running page? A missing host makes wxpage_wv_create return silently, which is
// how a login dialog ends up invisible with only a console.error to show for it.
import { spawn } from 'node:child_process';
import { mkdirSync } from 'node:fs';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const PORT = 9354;
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));

const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1680,1050','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/profile14','about:blank'], { stdio: 'ignore' });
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
const send = (m, p = {}, ms = 25000) => new Promise(res => { const i = ++id;
  const t = setTimeout(() => { pend.delete(i); res(null); }, ms);
  pend.set(i, r => { clearTimeout(t); res(r); });
  try { ws.send(JSON.stringify({ id: i, method: m, params: p })); } catch { clearTimeout(t); res(null); } });
await send('Runtime.enable'); await send('Page.enable');
console.log('goto');
send('Page.navigate', { url: 'https://192.168.100.211:8140/' });
await sleep(18000);

const probe = `(() => {
  var o = {};
  o.canvases = document.querySelectorAll('canvas').length;
  o.iframes = document.querySelectorAll('iframe').length;
  o.wvViews = (typeof Module !== 'undefined' && Module.wxwvViews) ? Module.wxwvViews.size : 'no Module.wxwvViews';
  o.hasWxCall = typeof Module !== 'undefined' && typeof Module.wxCall === 'function';
  o.hasWxwvPostRun = typeof Module !== 'undefined' && typeof Module.wxwvPostRun === 'function';
  o.wxwvBridge = typeof window.wxwvBridge;
  o.hasB3DCloud = typeof window.B3DCloud;
  o.hasHandleStudio = typeof window.HandleStudio;
  // the page divs wxpage_wv_create needs
  var divs = Array.from(document.querySelectorAll('div[id]')).map(d => d.id).filter(x => x && x.length < 40);
  o.pageDivs = divs.slice(0, 8);
  o.divCount = divs.length;
  return JSON.stringify(o);
})()`;
const r = await send('Runtime.evaluate', { expression: probe, returnByValue: true }, 20000);
console.log('=== WEBVIEW INFRASTRUCTURE ===');
console.log(r?.result?.result?.value || JSON.stringify(r?.result || {}).slice(0, 600));
ws.close(); chrome.kill(); await sleep(300); process.exit(0);
