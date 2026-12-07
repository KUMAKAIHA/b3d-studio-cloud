import { spawn } from 'node:child_process';
const TARGET = process.env.B3D_TARGET;
const TOK = process.env.B3D_TOK || '';
const PORT = 9502;
const sleep = ms => new Promise(r => setTimeout(r, ms));
const host = new URL(TARGET).hostname;
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1500,900','--remote-debugging-port=' + PORT,
   '--user-data-dir=C:/Users/Admin/AppData/Local/Temp/prof-click','about:blank'], { stdio: 'ignore' });
let dev = null;
for (let i = 0; i < 80; i++) { await sleep(500);
  try { const j = await (await fetch('http://127.0.0.1:' + PORT + '/json/version')).json();
        if (j.webSocketDebuggerUrl) { dev = j; break; } } catch {} }
if (!dev) { console.log('no chrome'); process.exit(1); }
const tab = await (await fetch('http://127.0.0.1:' + PORT + '/json/new?about:blank', { method: 'PUT' })).json();
const ws = new WebSocket(tab.webSocketDebuggerUrl);
await new Promise(r => ws.onopen = r);
let id = 0; const pend = new Map(); const logs = [];
ws.onmessage = e => { const m = JSON.parse(e.data);
  if (m.id && pend.has(m.id)) { const f = pend.get(m.id); pend.delete(m.id); f(m); return; }
  if (m.method === 'Runtime.consoleAPICalled') {
    logs.push((m.params.args || []).map(a => a.value ?? a.description ?? '').join(' '));
  }
  if (m.method === 'Runtime.exceptionThrown') {
    const d = m.params.exceptionDetails;
    logs.push('EXC ' + ((d.exception && d.exception.description) || d.text || '').split(String.fromCharCode(10))[0]);
  } };
const send = (m, p = {}, ms = 60000) => new Promise(res => { const i = ++id;
  const to = setTimeout(() => { pend.delete(i); res(null); }, ms);
  pend.set(i, r => { clearTimeout(to); res(r); });
  try { ws.send(JSON.stringify({ id: i, method: m, params: p })); } catch { clearTimeout(to); res(null); } });
await send('Page.enable'); await send('Runtime.enable'); await send('Network.enable');
if (TOK) await send('Network.setCookie', { name: 'b3d_sid', value: TOK, domain: host, path: '/', secure: true });
const q = async (expr) => { const r = await send('Runtime.evaluate', { expression: expr, returnByValue: true, awaitPromise: true }, 40000); return r && r.result && r.result.result ? r.result.result.value : undefined; };
await send('Page.navigate', { url: TARGET });
await sleep(35000);
console.log('  sign-in button exists: ' + await q('!!document.getElementById("b3d-signin")'));
console.log('  b3dLogin type: ' + await q('typeof window.b3dLogin'));
// click it for real and report what the page says afterwards
await q('document.getElementById("b3d-signin").click()');
await sleep(5000);
console.log('  loader message after click: ' + JSON.stringify(await q('(document.getElementById("b3d-load-msg")||{}).textContent')));
console.log('  any new tab opened: ' + await q('typeof window.__opened') );
const rel = logs.filter(s => /login|popup|拦截|sign|ticket/i.test(String(s)));
console.log('  login-related console lines: ' + rel.length);
rel.slice(0,6).forEach(s => console.log('    > ' + String(s).slice(0, 140)));
ws.close(); chrome.kill(); process.exit(0);