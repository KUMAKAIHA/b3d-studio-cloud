// List every failing request the page makes, with its URL. Guessing which resource
// 404s has failed before; this reports the actual URLs.
import { spawn } from 'node:child_process';
const TARGET = process.env.B3D_TARGET;
const TOK = process.env.B3D_TOK || '';
const PORT = 9496;
const sleep = ms => new Promise(r => setTimeout(r, ms));
const host = new URL(TARGET).hostname;
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1400,900','--remote-debugging-port=' + PORT,
   '--user-data-dir=C:/Users/Admin/AppData/Local/Temp/prof-404','about:blank'], { stdio: 'ignore' });
let dev = null;
for (let i = 0; i < 80; i++) { await sleep(500);
  try { const j = await (await fetch('http://127.0.0.1:' + PORT + '/json/version')).json();
        if (j.webSocketDebuggerUrl) { dev = j; break; } } catch {} }
if (!dev) { console.log('  chrome did not start'); process.exit(1); }
const tab = await (await fetch('http://127.0.0.1:' + PORT + '/json/new?about:blank', { method: 'PUT' })).json();
const ws = new WebSocket(tab.webSocketDebuggerUrl);
await new Promise(r => ws.onopen = r);
let id = 0; const pend = new Map(); const bad = [];
ws.onmessage = e => { const m = JSON.parse(e.data);
  if (m.id && pend.has(m.id)) { const f = pend.get(m.id); pend.delete(m.id); f(m); return; }
  if (m.method === 'Network.responseReceived') {
    const r = m.params.response;
    if (r.status >= 400) bad.push({ s: r.status, u: r.url });
  }
  if (m.method === 'Network.loadingFailed') {
    bad.push({ s: 'FAIL', u: (m.params.requestId || '?') });
  } };
const send = (m, p = {}, ms = 60000) => new Promise(res => { const i = ++id;
  const to = setTimeout(() => { pend.delete(i); res(null); }, ms);
  pend.set(i, r => { clearTimeout(to); res(r); });
  try { ws.send(JSON.stringify({ id: i, method: m, params: p })); } catch { clearTimeout(to); res(null); } });
await send('Page.enable'); await send('Network.enable');
if (TOK) await send('Network.setCookie', { name: 'b3d_sid', value: TOK, domain: host, path: '/', secure: true });
send('Page.navigate', { url: TARGET });
await sleep(70000);
const norm = bad.filter(b => typeof b.u === 'string' && b.u.startsWith('http'));
const seen = new Set(); const uniq = [];
for (const b of norm) { const k = b.s + ' ' + b.u; if (!seen.has(k)) { seen.add(k); uniq.push(b); } }
console.log('  failing requests: ' + uniq.length);
uniq.slice(0, 18).forEach(b => console.log('    ' + b.s + '  ' + b.u.replace(/^https?:\/\/[^/]+/, '').slice(0, 110)));
ws.close(); chrome.kill(); process.exit(0);