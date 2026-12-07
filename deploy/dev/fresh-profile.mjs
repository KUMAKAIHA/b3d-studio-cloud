// Fresh profile: no localStorage, no cache. If boolean3d still shows up here, it is not
// local - it is in the served file. If the wizard also shows up, that is the opposite
// cause: no local state, so the app asks again.
import { spawn } from 'node:child_process';
import { writeFileSync } from 'node:fs';
const TARGET = process.env.B3D_TARGET;
const TOK = process.env.B3D_TOK || '';
const PORT = 9504;
const sleep = ms => new Promise(r => setTimeout(r, ms));
const host = new URL(TARGET).hostname;
// delete the profile dir first so nothing at all survives
const PROF = 'C:/Users/Admin/AppData/Local/Temp/prof-fresh-' + Date.now();
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1400,900','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + PROF,'about:blank'], { stdio: 'ignore' });
let dev = null;
for (let i = 0; i < 80; i++) { await sleep(500);
  try { const j = await (await fetch('http://127.0.0.1:' + PORT + '/json/version')).json();
        if (j.webSocketDebuggerUrl) { dev = j; break; } } catch {} }
if (!dev) { console.log('no chrome'); process.exit(1); }
const tab = await (await fetch('http://127.0.0.1:' + PORT + '/json/new?about:blank', { method: 'PUT' })).json();
const ws = new WebSocket(tab.webSocketDebuggerUrl);
await new Promise(r => ws.onopen = r);
let id = 0; const pend = new Map(); const reqs = [];
ws.onmessage = e => { const m = JSON.parse(e.data);
  if (m.id && pend.has(m.id)) { const f = pend.get(m.id); pend.delete(m.id); f(m); return; }
  if (m.method === 'Network.responseReceived') reqs.push(m.params.response.url);
};
const send = (m, p = {}, ms = 60000) => new Promise(res => { const i = ++id;
  const to = setTimeout(() => { pend.delete(i); res(null); }, ms);
  pend.set(i, r => { clearTimeout(to); res(r); });
  try { ws.send(JSON.stringify({ id: i, method: m, params: p })); } catch { clearTimeout(to); res(null); } });
await send('Page.enable'); await send('Runtime.enable'); await send('Network.enable');
if (TOK) await send('Network.setCookie', { name: 'b3d_sid', value: TOK, domain: host, path: '/', secure: true });
const q = async (expr) => { const r = await send('Runtime.evaluate', { expression: expr, returnByValue: true, awaitPromise: true }, 30000); return r && r.result && r.result.result ? r.result.result.value : undefined; };
await send('Page.navigate', { url: TARGET });
await sleep(55000);
console.log('  localStorage keys in a brand-new profile: ' + await q('JSON.stringify(Object.keys(localStorage))'));
console.log('  B3DHelper defined (the box code):      ' + await q('typeof window.B3DHelper'));
console.log('  helper-downloads in the page code:     ' + await q('document.documentElement.innerHTML.indexOf("helper-downloads") >= 0'));
const js = reqs.filter(u => u.indexOf('bambustudio.js') >= 0);
console.log('  bambustudio.js fetched from:           ' + (js[0] ? js[0].slice(0, 70) : 'not seen'));
ws.close(); chrome.kill(); process.exit(0);