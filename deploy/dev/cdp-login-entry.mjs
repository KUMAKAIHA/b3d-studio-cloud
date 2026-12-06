// What happens when a user clicks the app own login, on the current stock bundle?
// This is the experience question, separate from whether the transport works.
import { spawn } from 'node:child_process';
import { writeFileSync, mkdirSync } from 'node:fs';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const PORT = 9390;
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1680,1050','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/profile30','about:blank'], { stdio: 'ignore' });
let dev = null;
for (let i = 0; i < 80; i++) { await sleep(500);
  try { const j = await (await fetch('http://127.0.0.1:' + PORT + '/json/version')).json();
        if (j.webSocketDebuggerUrl) { dev = j; break; } } catch {} }
if (!dev) { chrome.kill(); process.exit(1); }
const tab = await (await fetch('http://127.0.0.1:' + PORT + '/json/new?about:blank', { method: 'PUT' })).json();
const ws = new WebSocket(tab.webSocketDebuggerUrl);
await new Promise(r => ws.onopen = r);
let id = 0; const pend = new Map(); const logs = [];
ws.onmessage = e => { const m = JSON.parse(e.data);
  if (m.id && pend.has(m.id)) { const f = pend.get(m.id); pend.delete(m.id); f(m); return; }
  if (m.method === 'Runtime.consoleAPICalled') {
    const t = (m.params.args || []).map(a => a.value ?? a.description ?? '').join(' ');
    logs.push(t.slice(0, 160));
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

// call the app own login entry, the way the UI does
const probe = `(async () => {
  var o = {};
  o.hasB3DLogin = typeof window.b3dLogin;
  o.hasHandleStudio = typeof window.HandleStudio;
  o.hasB3DCloud = typeof window.B3DCloud;
  // the app login path: user_ticket_login via postMessage
  try {
    window.postMessage({command: 'user_ticket_login', sequence_id: '1', data: {ticket: 'probe'}}, '*');
    o.posted = true;
  } catch (e) { o.posted = 'threw: ' + e.message; }
  await new Promise(r => setTimeout(r, 4000));
  o.notice = (document.getElementById('b3d-notice') || {}).textContent || '';
  return JSON.stringify(o);
})()`;
const r = await send('Runtime.evaluate', { expression: probe, returnByValue: true, awaitPromise: true }, 40000);
console.log('=== APP LOGIN ENTRY ===');
console.log(r?.result?.result?.value || JSON.stringify(r?.result || {}).slice(0, 400));
console.log('=== CONSOLE (last 10) ===');
logs.slice(-10).forEach(l => console.log('  ' + l));
const shot = await send('Page.captureScreenshot', { format: 'png' }, 25000);
if (shot?.result?.data) { writeFileSync(OUT + '/login-attempt.png', Buffer.from(shot.result.data, 'base64')); console.log('shot login-attempt.png'); }
ws.close(); chrome.kill(); await sleep(300); process.exit(0);