// Capture exceptions on the broken container. The console was silent about them because
// only console.* was subscribed, not Runtime.exceptionThrown.
import { spawn } from 'node:child_process';
import { mkdirSync } from 'node:fs';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
mkdirSync(OUT, { recursive: true });
const PORT = 9480;
const sleep = ms => new Promise(r => setTimeout(r, ms));
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1200,800','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/prof-exc','about:blank'], { stdio: 'ignore' });
let dev = null;
for (let i = 0; i < 80; i++) { await sleep(500);
  try { const j = await (await fetch('http://127.0.0.1:' + PORT + '/json/version')).json();
        if (j.webSocketDebuggerUrl) { dev = j; break; } } catch {} }
if (!dev) { console.log('no chrome'); process.exit(1); }
const tab = await (await fetch('http://127.0.0.1:' + PORT + '/json/new?about:blank', { method: 'PUT' })).json();
const ws = new WebSocket(tab.webSocketDebuggerUrl);
await new Promise(r => ws.onopen = r);
let id = 0; const pend = new Map(); const exc = []; const errs = [];
ws.onmessage = e => { const m = JSON.parse(e.data);
  if (m.id && pend.has(m.id)) { const f = pend.get(m.id); pend.delete(m.id); f(m); return; }
  if (m.method === 'Runtime.exceptionThrown') {
    const d = m.params.exceptionDetails;
    exc.push((d.exception && d.exception.description || d.text || '').split('\n')[0].slice(0, 150));
  }
  if (m.method === 'Log.entryAdded' && m.params.entry.level === 'error') {
    errs.push(String(m.params.entry.text).slice(0, 130));
  } };
const send = (mth, p = {}, ms = 40000) => new Promise(res => { const i = ++id;
  const to = setTimeout(() => { pend.delete(i); res(null); }, ms);
  pend.set(i, r => { clearTimeout(to); res(r); });
  try { ws.send(JSON.stringify({ id: i, method: mth, params: p })); } catch { clearTimeout(to); res(null); } });
await send('Runtime.enable'); await send('Page.enable'); await send('Log.enable');
send('Page.navigate', { url: 'https://192.168.100.211:8140/' });
await sleep(32000);
console.log('  exceptions: ' + exc.length);
exc.slice(0, 6).forEach(x => console.log('    ! ' + x));
console.log('  log errors: ' + errs.length);
errs.slice(0, 6).forEach(x => console.log('    x ' + x));
ws.close(); chrome.kill(); process.exit(0);