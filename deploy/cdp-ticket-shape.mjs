// Does b3dCloudLogin post EXACTLY the message the app expects?
//
// GUI_App.cpp:6026 dispatches on {command:"user_ticket_login", data:{ticket}}. If the
// shape is wrong the app ignores it and nothing happens - the same silent failure as
// several earlier defects. So intercept postMessage and inspect it rather than
// trusting the code by eye.
import { spawn } from 'node:child_process';
import { mkdirSync } from 'node:fs';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const PORT = 9362;
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));

const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1440,900','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/profile21','about:blank'], { stdio: 'ignore' });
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
await sleep(18000);

const probe = `(() => {
  var captured = [];
  var orig = window.postMessage.bind(window);
  window.postMessage = function (m, o) {
    try { if (m && m.command) captured.push({ command: m.command, hasTicket: !!(m.data && m.data.ticket), ticket: (m.data && m.data.ticket) || '' }); } catch (e) {}
    return orig(m, o);
  };
  return (async () => {
    // do not await the full login poll; we only want the outgoing message
    var p = window.b3dCloudLogin('SHAPE-PROBE-TICKET');
    await new Promise(r => setTimeout(r, 1500));
    window.postMessage = orig;
    return JSON.stringify({ captured: captured.filter(c => c.command === 'user_ticket_login'),
                            all: captured.map(c => c.command) });
  })();
})()`;
const r = await send('Runtime.evaluate', { expression: probe, returnByValue: true, awaitPromise: true }, 40000);
console.log('=== CAPTURED POSTMESSAGES ===');
console.log(r?.result?.result?.value || JSON.stringify(r?.result || {}).slice(0, 400));
ws.close(); chrome.kill(); await sleep(300); process.exit(0);
