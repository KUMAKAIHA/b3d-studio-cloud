// After the wx.postMessage fix: does b3dCloudLogin reach the app at all now?
import { spawn } from 'node:child_process';
import { writeFileSync, mkdirSync } from 'node:fs';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const PORT = 9392;
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1680,1050','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/profile31','about:blank'], { stdio: 'ignore' });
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
    if (/b3d|ticket|user_login|script|blocked/i.test(t)) logs.push(t.slice(0, 170));
  }
};
const send = (m, p = {}, ms = 30000) => new Promise(res => { const i = ++id;
  const t = setTimeout(() => { pend.delete(i); res(null); }, ms);
  pend.set(i, r => { clearTimeout(t); res(r); });
  try { ws.send(JSON.stringify({ id: i, method: m, params: p })); } catch { clearTimeout(t); res(null); } });
await send('Runtime.enable'); await send('Page.enable');
console.log('goto');
send('Page.navigate', { url: 'https://192.168.100.211:8140/' });
await sleep(19000);

const probe = `(async () => {
  var o = { hasWx: typeof window.wx, hasWxPost: !!(window.wx && window.wx.postMessage) };
  var sent = null;
  if (window.wx && window.wx.postMessage) {
    var orig = window.wx.postMessage.bind(window.wx);
    window.wx.postMessage = function (m) { if (sent === null) sent = String(m).slice(0, 120); return orig(m); };
  }
  o.result = await window.b3dCloudLogin('probe-ticket-' + Date.now()).catch(e => 'threw:' + e);
  o.sentShape = sent;
  o.notice = (document.getElementById('b3d-notice') || {}).textContent || '';
  return JSON.stringify(o);
})()`;
const r = await send('Runtime.evaluate', { expression: probe, returnByValue: true, awaitPromise: true }, 60000);
console.log('=== RESULT ===');
console.log(r?.result?.result?.value || JSON.stringify(r?.result || {}).slice(0, 500));
console.log('=== CONSOLE ===');
logs.slice(-8).forEach(l => console.log('  ' + l));
ws.close(); chrome.kill(); await sleep(300); process.exit(0);