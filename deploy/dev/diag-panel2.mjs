import { spawn } from 'node:child_process';
const TARGET = process.env.B3D_TARGET;
const TOK = process.env.B3D_TOK || '';
const PORT = 9500;
const sleep = ms => new Promise(r => setTimeout(r, ms));
const host = new URL(TARGET).hostname;
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1500,900','--remote-debugging-port=' + PORT,
   '--user-data-dir=C:/Users/Admin/AppData/Local/Temp/prof-p3','about:blank'], { stdio: 'ignore' });
let dev = null;
for (let i = 0; i < 80; i++) { await sleep(500);
  try { const j = await (await fetch('http://127.0.0.1:' + PORT + '/json/version')).json();
        if (j.webSocketDebuggerUrl) { dev = j; break; } } catch {} }
if (!dev) { console.log('no chrome'); process.exit(1); }
const tab = await (await fetch('http://127.0.0.1:' + PORT + '/json/new?about:blank', { method: 'PUT' })).json();
const ws = new WebSocket(tab.webSocketDebuggerUrl);
await new Promise(r => ws.onopen = r);
let id = 0; const pend = new Map(); const errs = [];
ws.onmessage = e => { const m = JSON.parse(e.data);
  if (m.id && pend.has(m.id)) { const f = pend.get(m.id); pend.delete(m.id); f(m); return; }
  if (m.method === 'Runtime.exceptionThrown') {
    const d = m.params.exceptionDetails;
    errs.push(((d.exception && d.exception.description) || d.text || '').split(String.fromCharCode(10))[0]);
  } };
const send = (m, p = {}, ms = 60000) => new Promise(res => { const i = ++id;
  const to = setTimeout(() => { pend.delete(i); res(null); }, ms);
  pend.set(i, r => { clearTimeout(to); res(r); });
  try { ws.send(JSON.stringify({ id: i, method: m, params: p })); } catch { clearTimeout(to); res(null); } });
await send('Page.enable'); await send('Runtime.enable'); await send('Network.enable');
if (TOK) await send('Network.setCookie', { name: 'b3d_sid', value: TOK, domain: host, path: '/', secure: true });
const q = async (expr) => { const r = await send('Runtime.evaluate', { expression: expr, returnByValue: true, awaitPromise: true }, 30000); return r && r.result && r.result.result ? r.result.result.value : undefined; };
await send('Page.navigate', { url: TARGET.replace(/\/$/, '') + '/admin' });
await sleep(10000);
console.log('  panel html length: ' + await q('document.body.innerHTML.length'));
console.log('  script tags: ' + await q('document.querySelectorAll(String.fromCharCode(115)+"cript").length'));
console.log('  panel.js loaded: ' + await q('typeof document.querySelector("#reap").onclick'));
console.log('  #reap exists: ' + await q('!!document.getElementById("reap")'));
console.log('  #reap onclick type: ' + await q('typeof (document.getElementById("reap")||{}).onclick'));
console.log('  exceptions: ' + errs.length);
errs.slice(0,5).forEach(x => console.log('    ! ' + String(x).slice(0, 150)));
ws.close(); chrome.kill(); process.exit(0);