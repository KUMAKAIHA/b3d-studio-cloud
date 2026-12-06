// Wait past the first-run wizard's profile download, then capture the settled GUI.
import { spawn } from 'node:child_process';
import { writeFileSync, mkdirSync } from 'node:fs';

const TARGET = process.env.TARGET || 'https://192.168.100.211:8100/';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const PORT = 9336;
mkdirSync(OUT, { recursive: true });
const CHROME = 'C:/Program Files/Google/Chrome/Application/chrome.exe';

const chrome = spawn(CHROME, ['--headless=new','--no-sandbox','--ignore-certificate-errors',
  '--enable-unsafe-swiftshader','--use-angle=swiftshader','--window-size=1600,1000',
  '--remote-debugging-port=' + PORT, '--user-data-dir=' + OUT + '/profile4', 'about:blank'], { stdio: 'ignore' });
const sleep = ms => new Promise(r => setTimeout(r, ms));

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
const send = (m, p = {}, ms = 20000) => new Promise(res => {
  const i = ++id; const t = setTimeout(() => { pend.delete(i); res(null); }, ms);
  pend.set(i, r => { clearTimeout(t); res(r); });
  try { ws.send(JSON.stringify({ id: i, method: m, params: p })); } catch { clearTimeout(t); res(null); }
});
await send('Runtime.enable'); await send('Page.enable');
send('Page.navigate', { url: TARGET });
console.log('navigated; waiting 150s for first-run profile download...');

for (let i = 0; i < 15; i++) {
  await sleep(10000);
  const r = await send('Runtime.evaluate', { expression: "JSON.stringify({n:document.querySelectorAll('canvas').length,t:document.title})", returnByValue: true }, 8000);
  const v = r?.result?.result?.value;
  if (v) console.log('t=' + ((i + 1) * 10) + 's ' + v);
}
const shot = await send('Page.captureScreenshot', { format: 'png' }, 40000);
if (shot?.result?.data) { writeFileSync(OUT + '/slicer-settled.png', Buffer.from(shot.result.data, 'base64')); console.log('SHOT ok'); }
else console.log('SHOT failed');
ws.close(); chrome.kill(); await sleep(300); process.exit(0);
