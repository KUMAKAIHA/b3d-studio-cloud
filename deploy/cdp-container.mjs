// Real-browser check of the CONTAINER deployment (port 8140), including the
// in-page login bridge reaching the plugin inside that container.
import { spawn } from 'node:child_process';
import { writeFileSync, mkdirSync } from 'node:fs';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const PORT = 9344;
const TARGET = process.env.TARGET || 'https://192.168.100.211:8140/';
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--use-angle=swiftshader','--window-size=1680,1050','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/profile9','about:blank'], { stdio: 'ignore' });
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
const send = (m, p = {}, ms = 25000) => new Promise(res => { const i = ++id;
  const t = setTimeout(() => { pend.delete(i); res(null); }, ms);
  pend.set(i, r => { clearTimeout(t); res(r); });
  try { ws.send(JSON.stringify({ id: i, method: m, params: p })); } catch { clearTimeout(t); res(null); } });
await send('Runtime.enable'); await send('Page.enable');
console.log('goto', TARGET);
send('Page.navigate', { url: TARGET });
await sleep(16000);

const probe = `(async () => {
  const o = {};
  o.crossOriginIsolated = self.crossOriginIsolated;
  o.hasSAB = typeof SharedArrayBuffer !== 'undefined';
  o.canvases = document.querySelectorAll('canvas').length;
  o.title = document.title;
  o.handleStudio = typeof window.HandleStudio === 'function';
  o.bridge = [typeof window.b3dCloudLogin, typeof window.b3dCloudVersion];
  o.version = await window.b3dCloudVersion().catch(e => 'ERR');
  o.isLogin = await window.b3dCloudStatus().catch(e => 'ERR');
  return JSON.stringify(o);
})()`;
const r = await send('Runtime.evaluate', { expression: probe, awaitPromise: true, returnByValue: true }, 35000);
console.log('=== CONTAINER PAGE PROBE ===');
console.log(r?.result?.result?.value || JSON.stringify(r?.result || {}));
const shot = await send('Page.captureScreenshot', { format: 'png' }, 30000);
if (shot?.result?.data) { writeFileSync(OUT + '/container-8140.png', Buffer.from(shot.result.data, 'base64')); console.log('shot ok'); }
ws.close(); chrome.kill(); await sleep(300); process.exit(0);
