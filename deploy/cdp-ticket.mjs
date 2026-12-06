// Does b3dCloudLogin actually deliver the app's own command now?
// With a bad ticket the login should FAIL, and it must fail by the app's verdict
// rather than by a message the bridge invented.
import { spawn } from 'node:child_process';
import { mkdirSync } from 'node:fs';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const PORT = 9360;
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));

const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1440,900','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/profile20','about:blank'], { stdio: 'ignore' });
let dev = null;
for (let i = 0; i < 80; i++) { await sleep(500);
  try { const j = await (await fetch('http://127.0.0.1:' + PORT + '/json/version')).json();
        if (j.webSocketDebuggerUrl) { dev = j; break; } } catch {} }
if (!dev) { chrome.kill(); process.exit(1); }

const tab = await (await fetch('http://127.0.0.1:' + PORT + '/json/new?about:blank', { method: 'PUT' })).json();
const ws = new WebSocket(tab.webSocketDebuggerUrl);
await new Promise(r => ws.onopen = r);
let id = 0; const pend = new Map(); const logs = [];
ws.onmessage = e => {
  const m = JSON.parse(e.data);
  if (m.id && pend.has(m.id)) { const f = pend.get(m.id); pend.delete(m.id); f(m); return; }
  if (m.method === 'Runtime.consoleAPICalled') {
    const t = (m.params.args || []).map(a => a.value ?? a.description ?? '').join(' ');
    if (t.toLowerCase().includes('b3d') || t.includes('ticket') || t.includes('登录')) logs.push(t.slice(0, 140));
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

const probe = `(async () => {
  var o = {};
  o.hasLogin = typeof window.b3dCloudLogin === 'function';
  o.statusBefore = await window.b3dCloudStatus().catch(() => 'err');
  // bad ticket: the app's TicketLoginTask must reject it
  o.returned = await window.b3dCloudLogin('this-is-not-a-valid-ticket').catch(e => 'threw:' + e);
  o.statusAfter = await window.b3dCloudStatus().catch(() => 'err');
  o.notice = (document.getElementById('b3d-notice') || {}).textContent || '';
  return JSON.stringify(o);
})()`;
const r = await send('Runtime.evaluate', { expression: probe, returnByValue: true, awaitPromise: true }, 90000);
console.log('=== TICKET PATH ===');
console.log(r?.result?.result?.value || JSON.stringify(r?.result || {}).slice(0, 500));
console.log('=== CONSOLE ===');
logs.slice(-10).forEach(l => console.log('  ' + l));
ws.close(); chrome.kill(); await sleep(300); process.exit(0);
