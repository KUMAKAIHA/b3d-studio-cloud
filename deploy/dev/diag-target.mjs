// Point a local headless Chrome at an arbitrary deployment and report what it rendered.
// B3D_TARGET = page url, B3D_TOK = b3d_sid cookie value.
import { spawn } from 'node:child_process';
const TARGET = process.env.B3D_TARGET;
const TOK = process.env.B3D_TOK || '';
const PORT = 9494;
const sleep = ms => new Promise(r => setTimeout(r, ms));
const host = new URL(TARGET).hostname;
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1400,900','--remote-debugging-port=' + PORT,
   '--user-data-dir=C:/Users/Admin/AppData/Local/Temp/prof-diag','about:blank'], { stdio: 'ignore' });
let dev = null;
for (let i = 0; i < 80; i++) { await sleep(500);
  try { const j = await (await fetch('http://127.0.0.1:' + PORT + '/json/version')).json();
        if (j.webSocketDebuggerUrl) { dev = j; break; } } catch {} }
if (!dev) { console.log('  chrome did not start'); process.exit(1); }
const tab = await (await fetch('http://127.0.0.1:' + PORT + '/json/new?about:blank', { method: 'PUT' })).json();
const ws = new WebSocket(tab.webSocketDebuggerUrl);
await new Promise(r => ws.onopen = r);
let id = 0; const pend = new Map();
ws.onmessage = e => { const m = JSON.parse(e.data);
  if (m.id && pend.has(m.id)) { const f = pend.get(m.id); pend.delete(m.id); f(m); } };
const send = (m, p = {}, ms = 60000) => new Promise(res => { const i = ++id;
  const to = setTimeout(() => { pend.delete(i); res(null); }, ms);
  pend.set(i, r => { clearTimeout(to); res(r); });
  try { ws.send(JSON.stringify({ id: i, method: m, params: p })); } catch { clearTimeout(to); res(null); } });
await send('Page.enable'); await send('Network.enable'); await send('Runtime.enable');
if (TOK) await send('Network.setCookie', { name: 'b3d_sid', value: TOK, domain: host, path: '/', secure: true });
send('Page.navigate', { url: TARGET });
await sleep(75000);
const q = async (expr) => { const r = await send('Runtime.evaluate', { expression: expr, returnByValue: true }, 30000); return r?.result?.result?.value; };
console.log('  canvases: ' + await q('document.querySelectorAll(String.fromCharCode(99)+"anvas").length'));
console.log('  loader visible: ' + await q('!!document.getElementById("b3d-load")'));
console.log('  Module: ' + await q('typeof Module'));
console.log('  body: ' + JSON.stringify(String(await q('(document.body.innerText||"").slice(0,60)'))));
ws.close(); chrome.kill(); process.exit(0);