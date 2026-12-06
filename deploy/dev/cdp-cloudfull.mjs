// Exercise the full cloud command surface from inside the real page.
// This is what "the official plugin is really reachable" means in practice:
// every call goes browser -> wss -> gateway -> agentd -> libbambu_networking.so.
import { spawn } from 'node:child_process';
import { writeFileSync, mkdirSync } from 'node:fs';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const PORT = 9346;
const TARGET = process.env.TARGET || 'https://192.168.100.211:8140/';
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));

const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--use-angle=swiftshader','--window-size=1680,1050','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/profile10','about:blank'], { stdio: 'ignore' });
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
console.log('goto', TARGET);
send('Page.navigate', { url: TARGET });
await sleep(15000);

// Drive the raw protocol from the page so every hop is the real one.
const probe = `(async () => {
  const out = { calls: {} };
  const ws = new WebSocket((location.protocol === 'https:' ? 'wss://' : 'ws://') + location.host + '/cloud');
  const waiters = {};
  let seq = 1;
  await new Promise(r => { ws.onopen = r; setTimeout(r, 8000); });
  ws.onmessage = ev => {
    const m = JSON.parse(ev.data);
    if (m.type === 'reply' && waiters[m.id]) { waiters[m.id](m); delete waiters[m.id]; }
    if (m.type === 'event') { (out.events = out.events || []).push(m.name + ':' + (m.payload || '').slice(0, 40)); }
  };
  const call = (cmd, payload, t) => new Promise(res => {
    const id = String(seq++);
    waiters[id] = res;
    ws.send(JSON.stringify({ id, cmd, payload: payload || '' }));
    setTimeout(() => { if (waiters[id]) { delete waiters[id]; res({ status: 'timeout' }); } }, t || 20000);
  });
  out.calls.version        = await call('version', '', 8000);
  out.calls.host           = await call('host', '', 8000);
  out.calls.is_login       = await call('is_login', '', 8000);
  out.calls.server_conn    = await call('server_connected', '', 8000);
  out.calls.connect_server = await call('connect_server', '', 20000);
  out.calls.login_cmd      = await call('login_cmd', '', 12000);
  out.calls.logout_cmd     = await call('logout_cmd', '', 12000);
  out.calls.print_info     = await call('print_info', '', 20000);
  out.calls.bind_ticket    = await call('bind_ticket', '', 20000);
  out.calls.discovery      = await call('start_discovery', '1', 12000);
  ws.close();
  return JSON.stringify(out);
})()`;
const r = await send('Runtime.evaluate', { expression: probe, awaitPromise: true, returnByValue: true }, 120000);
console.log('=== CLOUD SURFACE (from the page) ===');
console.log(r?.result?.result?.value || JSON.stringify(r?.result || {}).slice(0, 800));
const shot = await send('Page.captureScreenshot', { format: 'png' }, 30000);
if (shot?.result?.data) writeFileSync(OUT + '/cloudfull.png', Buffer.from(shot.result.data, 'base64'));
ws.close(); chrome.kill(); await sleep(300); process.exit(0);
