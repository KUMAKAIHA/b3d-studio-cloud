// Which script creates b3d-projects-bambu / b3d-keyring-agreed? List every JS the page
// loads, then fetch each and grep for the keys.
import { spawn } from 'node:child_process';
const TARGET = 'https://slicers.boolean3d.com/bambu/2.09.02.62-24/';
const PORT = 9512;
const sleep = ms => new Promise(r => setTimeout(r, ms));
const PROF = 'C:/Users/Admin/AppData/Local/Temp/prof-scripts-' + Date.now();
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--remote-debugging-port=' + PORT, '--user-data-dir=' + PROF, 'about:blank'], { stdio: 'ignore' });
let dev = null;
for (let i = 0; i < 80; i++) { await sleep(500);
  try { const j = await (await fetch('http://127.0.0.1:' + PORT + '/json/version')).json();
        if (j.webSocketDebuggerUrl) { dev = j; break; } } catch {} }
const tab = await (await fetch('http://127.0.0.1:' + PORT + '/json/new?about:blank', { method: 'PUT' })).json();
const ws = new WebSocket(tab.webSocketDebuggerUrl);
await new Promise(r => ws.onopen = r);
let id = 0; const pend = new Map(); const urls = new Set();
ws.onmessage = e => { const m = JSON.parse(e.data);
  if (m.id && pend.has(m.id)) { const f = pend.get(m.id); pend.delete(m.id); f(m); return; }
  if (m.method === 'Network.responseReceived') { const u = m.params.response.url; if (/\.(js|mjs)(\?|$)/.test(u)) urls.add(u); }
};
const send = (m, p = {}, ms = 60000) => new Promise(res => { const i = ++id;
  const to = setTimeout(() => { pend.delete(i); res(null); }, ms);
  pend.set(i, r => { clearTimeout(to); res(r); });
  try { ws.send(JSON.stringify({ id: i, method: m, params: p })); } catch { clearTimeout(to); res(null); } });
await send('Page.enable'); await send('Network.enable');
send('Page.navigate', { url: TARGET });
await sleep(30000);
console.log('  js files loaded: ' + urls.size);
for (const u of urls) console.log('    ' + u.replace(TARGET, './'));
ws.close(); chrome.kill(); process.exit(0);