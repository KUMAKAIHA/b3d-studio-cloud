// Verify the login bridge behaves like the desktop app's webview host:
// the app posts {command:"get_localhost_url"} and must get a usable callback.
import { spawn } from 'node:child_process';
import { writeFileSync, mkdirSync } from 'node:fs';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const PORT = 9348;
const TARGET = process.env.TARGET || 'https://192.168.100.211:8140/';
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));

const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--use-angle=swiftshader','--window-size=1680,1050','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/profile11','about:blank'], { stdio: 'ignore' });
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
const send = (m, p = {}, ms = 30000) => new Promise(res => { const i = ++id;
  const t = setTimeout(() => { pend.delete(i); res(null); }, ms);
  pend.set(i, r => { clearTimeout(t); res(r); });
  try { ws.send(JSON.stringify({ id: i, method: m, params: p })); } catch { clearTimeout(t); res(null); } });
await send('Runtime.enable'); await send('Page.enable');
console.log('goto', TARGET);
send('Page.navigate', { url: TARGET });
await sleep(15000);

const probe = `(async () => {
  const got = [];
  const onMsg = e => { if (e.data && e.data.command) got.push(e.data); };
  window.addEventListener('message', onMsg);

  // 1. the exact handshake the desktop webview host performs
  window.postMessage({ command: 'get_localhost_url', sequence_id: '42' }, '*');
  await new Promise(r => setTimeout(r, 1500));

  // 2. what a signed-out app should receive
  window.postMessage({ command: 'get_login_info' }, '*');
  await new Promise(r => setTimeout(r, 2500));

  window.removeEventListener('message', onMsg);
  return JSON.stringify({ got, hasHandleStudio: typeof window.HandleStudio === 'function',
                          helpers: [typeof window.b3dLogin, typeof window.b3dCloudLogin,
                                    typeof window.b3dCloudStatus, typeof window.b3dCloudVersion] });
})()`;
const r = await send('Runtime.evaluate', { expression: probe, awaitPromise: true, returnByValue: true }, 40000);
console.log('=== LOGIN UI PROBE ===');
console.log(r?.result?.result?.value || JSON.stringify(r?.result || {}).slice(0, 600));
const shot = await send('Page.captureScreenshot', { format: 'png' }, 30000);
if (shot?.result?.data) writeFileSync(OUT + '/loginui.png', Buffer.from(shot.result.data, 'base64'));
ws.close(); chrome.kill(); await sleep(300); process.exit(0);
