// What is the first-run wizard actually waiting on? Capture console + network
// while it sits on "Downloading...".
import { spawn } from 'node:child_process';
import { writeFileSync, mkdirSync } from 'node:fs';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const PORT = 9337;
mkdirSync(OUT, { recursive: true });
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1600,1000','--remote-debugging-port=' + PORT,'--user-data-dir=' + OUT + '/profile5','about:blank'],
  { stdio: 'ignore' });
const sleep = ms => new Promise(r => setTimeout(r, ms));
let dev = null;
for (let i = 0; i < 80; i++) { await sleep(500);
  try { const j = await (await fetch('http://127.0.0.1:' + PORT + '/json/version')).json(); if (j.webSocketDebuggerUrl) { dev = j; break; } } catch {} }
if (!dev) { chrome.kill(); process.exit(1); }
const tab = await (await fetch('http://127.0.0.1:' + PORT + '/json/new?about:blank', { method: 'PUT' })).json();
const ws = new WebSocket(tab.webSocketDebuggerUrl);
await new Promise(r => ws.onopen = r);
let id = 0; const pend = new Map(); const ev = [];
ws.onmessage = e => { const m = JSON.parse(e.data);
  if (m.id && pend.has(m.id)) { const f = pend.get(m.id); pend.delete(m.id); f(m); return; }
  if (m.method === 'Runtime.consoleAPICalled') {
    const t = (m.params.args||[]).map(a=>a.value??a.description??'').join(' ');
    if (/download|fetch|profile|preset|vendor|http|error|fail/i.test(t)) ev.push('[c] ' + t.slice(0,220));
  }
  if (m.method === 'Network.requestWillBeSent') { const u = m.params.request.url;
    if (!u.startsWith('https://192.168.100.211')) ev.push('[net] ' + u.slice(0,120)); }
  if (m.method === 'Network.loadingFailed') ev.push('[netfail] ' + m.params.errorText + ' ' + (m.params.requestId||''));
};
const send = (m, p = {}, ms = 15000) => new Promise(res => { const i = ++id;
  const t = setTimeout(() => { pend.delete(i); res(null); }, ms);
  pend.set(i, r => { clearTimeout(t); res(r); });
  try { ws.send(JSON.stringify({ id: i, method: m, params: p })); } catch { clearTimeout(t); res(null); } });
await send('Runtime.enable'); await send('Network.enable'); await send('Page.enable');
send('Page.navigate', { url: 'https://192.168.100.211:8100/' });
await sleep(75000);
const r = await send('Runtime.evaluate', { expression: "JSON.stringify({n:document.querySelectorAll('canvas').length,t:document.title,txt:(document.body.innerText||'').slice(0,300)})", returnByValue: true }, 10000);
console.log('STATE ' + (r?.result?.result?.value || '?'));
console.log('=== SIGNALS (' + ev.length + ') ===');
[...new Set(ev)].slice(0, 35).forEach(e => console.log(e));
const shot = await send('Page.captureScreenshot', { format: 'png' }, 30000);
if (shot?.result?.data) writeFileSync(OUT + '/wizard.png', Buffer.from(shot.result.data, 'base64'));
ws.close(); chrome.kill(); await sleep(300); process.exit(0);
