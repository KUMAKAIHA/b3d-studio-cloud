// Local chrome against the 202 container: full CDP, so console and exceptions are
// visible. The browserless API kept rejecting the parameters I needed.
import { spawn } from 'node:child_process';
import { readFileSync, mkdirSync } from 'node:fs';
const TOK = (process.env.B3D_TOK || '').trim();
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
mkdirSync(OUT, { recursive: true });
const PORT = 9490;
const sleep = ms => new Promise(r => setTimeout(r, ms));
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1400,900','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/prof-202','about:blank'], { stdio: 'ignore' });
let dev = null;
for (let i = 0; i < 80; i++) { await sleep(500);
  try { const j = await (await fetch('http://127.0.0.1:' + PORT + '/json/version')).json();
        if (j.webSocketDebuggerUrl) { dev = j; break; } } catch {} }
if (!dev) { console.log('no chrome'); chrome.kill(); process.exit(1); }
const tab = await (await fetch('http://127.0.0.1:' + PORT + '/json/new?about:blank', { method: 'PUT' })).json();
const ws = new WebSocket(tab.webSocketDebuggerUrl);
await new Promise(r => ws.onopen = r);
let id = 0; const pend = new Map(); const logs = []; const excs = [];
ws.onmessage = e => { const m = JSON.parse(e.data);
  if (m.id && pend.has(m.id)) { const f = pend.get(m.id); pend.delete(m.id); f(m); return; }
  if (m.method === 'Runtime.consoleAPICalled') {
    logs.push({ t: m.params.type, s: (m.params.args || []).map(a => a.value ?? a.description ?? '').join(' ') });
  }
  if (m.method === 'Runtime.exceptionThrown') {
    const d = m.params.exceptionDetails;
    excs.push(((d.exception && d.exception.description) || d.text || '').split(String.fromCharCode(10)).slice(0,3).join(' | '));
  } };
const send = (m, p = {}, ms = 60000) => new Promise(res => { const i = ++id;
  const to = setTimeout(() => { pend.delete(i); res(null); }, ms);
  pend.set(i, r => { clearTimeout(to); res(r); });
  try { ws.send(JSON.stringify({ id: i, method: m, params: p })); } catch { clearTimeout(to); res(null); } });
await send('Runtime.enable'); await send('Page.enable'); await send('Network.enable');
// Set the session cookie before navigating - the gate rejects everything else.
await send('Network.setCookie', { name: 'b3d_sid', value: TOK, domain: '192.168.100.202', path: '/', secure: true });
console.log('  navigating with the session cookie');
send('Page.navigate', { url: 'https://192.168.100.202:8098/' });
await sleep(60000);
const ev = async (expr) => { const r = await send('Runtime.evaluate', { expression: expr, returnByValue: true }, 30000); return r?.result?.result?.value; };
console.log('  canvases: ' + await ev('document.querySelectorAll(String.fromCharCode(99)+"anvas").length'));
console.log('  loader present: ' + await ev('!!document.getElementById("b3d-load")'));
console.log('  Module type: ' + await ev('typeof Module'));
console.log('  body text: ' + JSON.stringify(String(await ev('(document.body.innerText||"").slice(0,120)'))));
const bad = logs.filter(l => /error|fail|not defined|undefined/i.test(l.s) || l.t === 'error');
console.log('  console errors: ' + bad.length);
bad.slice(0, 6).forEach(l => console.log('    ! ' + String(l.s).slice(0, 150)));
console.log('  exceptions: ' + excs.length);
excs.slice(0, 4).forEach(x => console.log('    x ' + x.slice(0, 160)));
ws.close(); chrome.kill(); process.exit(0);