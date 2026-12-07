import { spawn } from 'node:child_process';
const TARGET = 'https://slicers.boolean3d.com/bambu/2.09.02.62-24/';
const PORT = 9510;
const sleep = ms => new Promise(r => setTimeout(r, ms));
const PROF = 'C:/Users/Admin/AppData/Local/Temp/prof-theirs-' + Date.now();
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1400,900','--remote-debugging-port=' + PORT, '--user-data-dir=' + PROF, 'about:blank'], { stdio: 'ignore' });
let dev = null;
for (let i = 0; i < 80; i++) { await sleep(500);
  try { const j = await (await fetch('http://127.0.0.1:' + PORT + '/json/version')).json();
        if (j.webSocketDebuggerUrl) { dev = j; break; } } catch {} }
if (!dev) { console.log('no chrome'); process.exit(1); }
const tab = await (await fetch('http://127.0.0.1:' + PORT + '/json/new?about:blank', { method: 'PUT' })).json();
const ws = new WebSocket(tab.webSocketDebuggerUrl);
await new Promise(r => ws.onopen = r);
let id = 0; const pend = new Map();
ws.onmessage = e => { const m = JSON.parse(e.data); if (m.id && pend.has(m.id)) { const f = pend.get(m.id); pend.delete(m.id); f(m); } };
const send = (m, p = {}, ms = 60000) => new Promise(res => { const i = ++id;
  const to = setTimeout(() => { pend.delete(i); res(null); }, ms);
  pend.set(i, r => { clearTimeout(to); res(r); });
  try { ws.send(JSON.stringify({ id: i, method: m, params: p })); } catch { clearTimeout(to); res(null); } });
await send('Page.enable'); await send('Runtime.enable');
const q = async (e) => { const r = await send('Runtime.evaluate', { expression: e, returnByValue: true, awaitPromise: true }, 30000); return r && r.result && r.result.result ? r.result.result.value : undefined; };

for (let pass = 1; pass <= 2; pass++) {
  await send('Page.navigate', { url: TARGET });
  await sleep(50000);
  const txt = String(await q('(document.body.innerText||"").slice(0,200)') || '');
  console.log('  pass ' + pass + ': canvases=' + await q('document.querySelectorAll(String.fromCharCode(99)+"anvas").length') +
    '  body=' + JSON.stringify(txt.replace(/\s+/g, ' ').slice(0, 90)));
  console.log('    storage: ' + await q('JSON.stringify(Object.keys(localStorage))'));
}
ws.close(); chrome.kill(); process.exit(0);