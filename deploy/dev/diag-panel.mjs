import { spawn } from 'node:child_process';
const TARGET = process.env.B3D_TARGET;
const TOK = process.env.B3D_TOK || '';
const PORT = 9498;
const sleep = ms => new Promise(r => setTimeout(r, ms));
const host = new URL(TARGET).hostname;
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1500,900','--remote-debugging-port=' + PORT,
   '--user-data-dir=C:/Users/Admin/AppData/Local/Temp/prof-wiz2','about:blank'], { stdio: 'ignore' });
let dev = null;
for (let i = 0; i < 80; i++) { await sleep(500);
  try { const j = await (await fetch('http://127.0.0.1:' + PORT + '/json/version')).json();
        if (j.webSocketDebuggerUrl) { dev = j; break; } } catch {} }
if (!dev) { console.log('  chrome did not start'); process.exit(1); }
const tab = await (await fetch('http://127.0.0.1:' + PORT + '/json/new?about:blank', { method: 'PUT' })).json();
const ws = new WebSocket(tab.webSocketDebuggerUrl);
await new Promise(r => ws.onopen = r);
let id = 0; const pend = new Map(); const logs = [];
ws.onmessage = e => { const m = JSON.parse(e.data);
  if (m.id && pend.has(m.id)) { const f = pend.get(m.id); pend.delete(m.id); f(m); return; }
  if (m.method === 'Runtime.consoleAPICalled') {
    logs.push({ t: m.params.type, s: (m.params.args || []).map(a => a.value ?? a.description ?? '').join(' ') });
  }
  if (m.method === 'Runtime.exceptionThrown') {
    const d = m.params.exceptionDetails;
    logs.push({ t: 'EXC', s: ((d.exception && d.exception.description) || d.text || '').split(String.fromCharCode(10)).slice(0,2).join(' | ') });
  } };
const send = (m, p = {}, ms = 60000) => new Promise(res => { const i = ++id;
  const to = setTimeout(() => { pend.delete(i); res(null); }, ms);
  pend.set(i, r => { clearTimeout(to); res(r); });
  try { ws.send(JSON.stringify({ id: i, method: m, params: p })); } catch { clearTimeout(to); res(null); } });
await send('Page.enable'); await send('Runtime.enable'); await send('Network.enable');
if (TOK) await send('Network.setCookie', { name: 'b3d_sid', value: TOK, domain: host, path: '/', secure: true });
const q = async (expr) => { const r = await send('Runtime.evaluate', { expression: expr, returnByValue: true, awaitPromise: true }, 40000); return r?.result?.result?.value; };

const panelUrl = TARGET.replace(/\/$/, '') + '/admin';
await send('Page.navigate', { url: panelUrl });
await sleep(12000);
console.log('  panel buttons: ' + await q('document.querySelectorAll(String.fromCharCode(35)+"reap," + String.fromCharCode(35)+"logout").length'));
const clickJs = '(async function(){ try {'
  + ' } catch (e) { return "ERR " + e.message; } })()';
console.log('  reap click: ' + await q(clickJs));
const panelErrs = logs.filter(l => l.t === 'EXC' || l.t === 'error');
console.log('  panel errors: ' + panelErrs.length);
panelErrs.slice(0, 5).forEach(l => console.log('    ! ' + String(l.s).slice(0, 140)));

logs.length = 0;
await send('Page.navigate', { url: TARGET });
await sleep(55000);
console.log('  storage keys: ' + await q('JSON.stringify(Object.keys(localStorage))'));
console.log('  canvases: ' + await q('document.querySelectorAll(String.fromCharCode(99)+"anvas").length'));
ws.close(); chrome.kill(); process.exit(0);