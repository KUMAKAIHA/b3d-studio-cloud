// Two independent browser contexts, one app each: do they get separate sessions?
// The session directories are proven separate; this checks the path a user takes.
import { spawn } from 'node:child_process';
import { mkdirSync } from 'node:fs';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const PORT = 9396;
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1400,900','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/profile-iso','about:blank'], { stdio: 'ignore' });
let dev = null;
for (let i = 0; i < 80; i++) { await sleep(500);
  try { const j = await (await fetch('http://127.0.0.1:' + PORT + '/json/version')).json();
        if (j.webSocketDebuggerUrl) { dev = j; break; } } catch {} }
if (!dev) { console.log('no chrome'); chrome.kill(); process.exit(1); }

async function openTab(url, label) {
  const t = await (await fetch('http://127.0.0.1:' + PORT + '/json/new?about:blank', { method: 'PUT' })).json();
  const ws = new WebSocket(t.webSocketDebuggerUrl);
  await new Promise(r => ws.onopen = r);
  let id = 0; const pend = new Map();
  ws.onmessage = e => { const m = JSON.parse(e.data);
    if (m.id && pend.has(m.id)) { const f = pend.get(m.id); pend.delete(m.id); f(m); } };
  const send = (mth, p = {}, ms = 30000) => new Promise(res => { const i2 = ++id;
    const to = setTimeout(() => { pend.delete(i2); res(null); }, ms);
    pend.set(i2, r => { clearTimeout(to); res(r); });
    try { ws.send(JSON.stringify({ id: i2, method: mth, params: p })); } catch { clearTimeout(to); res(null); } });
  await send('Runtime.enable'); await send('Page.enable');
  send('Page.navigate', { url });
  return { ws, send, label };
}

const A = await openTab('https://192.168.100.211:8140/', 'A');
await sleep(18000);
const B = await openTab('https://192.168.100.211:8140/', 'B');
await sleep(18000);

const probe = `(async () => {
  var o = {};
  o.ver = await window.b3dCloudVersion().catch(e => 'err');
  o.login = await window.b3dCloudStatus().catch(e => 'err');
  o.host = await window.b3dCloudHost().catch(e => 'err');
  return JSON.stringify(o);
})()`;

for (const T of [A, B]) {
  const r = await T.send('Runtime.evaluate', { expression: probe, returnByValue: true, awaitPromise: true }, 40000);
  console.log('  tab ' + T.label + ' ->', r?.result?.result?.value || 'no result');
}

A.ws.close(); B.ws.close(); chrome.kill(); await sleep(300); process.exit(0);