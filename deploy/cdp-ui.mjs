// Drive the real GUI: dismiss the first-run wizard and screenshot the workspace.
// This is the "does it actually look and behave like the desktop app" test.
import { spawn } from 'node:child_process';
import { writeFileSync, mkdirSync } from 'node:fs';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const PORT = 9338;
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--use-angle=swiftshader','--window-size=1680,1050','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/profile6','about:blank'], { stdio: 'ignore' });
let dev = null;
for (let i = 0; i < 80; i++) { await sleep(500);
  try { const j = await (await fetch('http://127.0.0.1:' + PORT + '/json/version')).json(); if (j.webSocketDebuggerUrl) { dev = j; break; } } catch {} }
if (!dev) { chrome.kill(); process.exit(1); }
const tab = await (await fetch('http://127.0.0.1:' + PORT + '/json/new?about:blank', { method: 'PUT' })).json();
const ws = new WebSocket(tab.webSocketDebuggerUrl);
await new Promise(r => ws.onopen = r);
let id = 0; const pend = new Map();
ws.onmessage = e => { const m = JSON.parse(e.data); if (m.id && pend.has(m.id)) { const f = pend.get(m.id); pend.delete(m.id); f(m); } };
const send = (m, p = {}, ms = 20000) => new Promise(res => { const i = ++id;
  const t = setTimeout(() => { pend.delete(i); res(null); }, ms);
  pend.set(i, r => { clearTimeout(t); res(r); });
  try { ws.send(JSON.stringify({ id: i, method: m, params: p })); } catch { clearTimeout(t); res(null); } });
await send('Runtime.enable'); await send('Page.enable');
send('Page.navigate', { url: 'https://192.168.100.211:8100/' });

// let the app boot past the preset scan
for (let i = 0; i < 10; i++) { await sleep(6000);
  const r = await send('Runtime.evaluate', { expression: "document.querySelectorAll('canvas').length", returnByValue: true }, 8000);
  if ((r?.result?.result?.value || 0) > 10) break; }
console.log('booted');

// The wizard is a native (wasm) window, so we click at its button position
// rather than querying the DOM. Cancel/close sits bottom-right of the dialog.
const click = async (x, y) => {
  for (const type of ['mousePressed', 'mouseReleased'])
    await send('Input.dispatchMouseEvent', { type, x, y, button: 'left', clickCount: 1 }, 8000);
};
const key = async (k, code, vk) => {
  await send('Input.dispatchKeyEvent', { type: 'keyDown', key: k, code, windowsVirtualKeyCode: vk }, 8000);
  await send('Input.dispatchKeyEvent', { type: 'keyUp', key: k, code, windowsVirtualKeyCode: vk }, 8000);
};
const shot = async name => { const s = await send('Page.captureScreenshot', { format: 'png' }, 30000);
  if (s?.result?.data) { writeFileSync(OUT + '/' + name, Buffer.from(s.result.data, 'base64')); console.log('shot ' + name); } };

await shot('ui-01-boot.png');

// ESC often closes the wizard
await key('Escape', 'Escape', 27); await sleep(2500); await shot('ui-02-esc.png');
// click the dialog's cancel area (bottom right of the wizard frame ~ (1100, 800))
await click(1100, 800); await sleep(2500); await shot('ui-03-click.png');

// report what windows exist
const info = await send('Runtime.evaluate', { expression: "JSON.stringify({n:document.querySelectorAll('canvas').length,t:document.title})", returnByValue: true }, 10000);
console.log('INFO ' + (info?.result?.result?.value || '?'));
ws.close(); chrome.kill(); await sleep(300); process.exit(0);
