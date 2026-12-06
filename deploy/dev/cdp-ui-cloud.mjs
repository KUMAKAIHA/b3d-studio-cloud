// Does the GUI itself reach the cloud bridge? So far every cloud proof was
// protocol-level. This clicks into the Device tab and the account area and
// captures what the app does, to see whether the real UI drives our bridge.
import { spawn } from 'node:child_process';
import { writeFileSync, mkdirSync } from 'node:fs';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const PORT = 9350;
const TARGET = process.env.TARGET || 'https://192.168.100.211:8140/';
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));

const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--use-angle=swiftshader','--window-size=1680,1050','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/profile12','about:blank'], { stdio: 'ignore' });
let dev = null;
for (let i = 0; i < 80; i++) { await sleep(500);
  try { const j = await (await fetch('http://127.0.0.1:' + PORT + '/json/version')).json();
        if (j.webSocketDebuggerUrl) { dev = j; break; } } catch {} }
if (!dev) { chrome.kill(); process.exit(1); }

const tab = await (await fetch('http://127.0.0.1:' + PORT + '/json/new?about:blank', { method: 'PUT' })).json();
const ws = new WebSocket(tab.webSocketDebuggerUrl);
await new Promise(r => ws.onopen = r);
let id = 0; const pend = new Map();
const logs = [];
ws.onmessage = e => {
  const m = JSON.parse(e.data);
  if (m.id && pend.has(m.id)) { const f = pend.get(m.id); pend.delete(m.id); f(m); return; }
  if (m.method === 'Runtime.consoleAPICalled') {
    const t = (m.params.args||[]).map(a=>a.value??a.description??'').join(' ');
    if (/NetworkAgent|network|cloud|login|bambu_network|HandleStudio|b3d/i.test(t)) logs.push(t.slice(0,180));
  }
  if (m.method === 'Runtime.exceptionThrown')
    logs.push('[exc] ' + (m.params.exceptionDetails?.exception?.description || '').slice(0,200));
};
const send = (m, p = {}, ms = 30000) => new Promise(res => { const i = ++id;
  const t = setTimeout(() => { pend.delete(i); res(null); }, ms);
  pend.set(i, r => { clearTimeout(t); res(r); });
  try { ws.send(JSON.stringify({ id: i, method: m, params: p })); } catch { clearTimeout(t); res(null); } });
await send('Runtime.enable'); await send('Page.enable');
console.log('goto', TARGET);
send('Page.navigate', { url: TARGET });
await sleep(20000);

const click = async (x, y) => {
  for (const type of ['mousePressed','mouseReleased'])
    await send('Input.dispatchMouseEvent', { type, x, y, button: 'left', clickCount: 1 }, 8000);
};

// Device tab is the third tab in the top bar
console.log('clicking Device tab');
await click(430, 50);
await sleep(6000);
const shot1 = await send('Page.captureScreenshot', { format: 'png' }, 30000);
if (shot1?.result?.data) writeFileSync(OUT + '/ui-device.png', Buffer.from(shot1.result.data, 'base64'));

// the account/login area is normally top-right of the tab bar
console.log('clicking account area');
await click(1580, 18);
await sleep(6000);
const shot2 = await send('Page.captureScreenshot', { format: 'png' }, 30000);
if (shot2?.result?.data) writeFileSync(OUT + '/ui-account.png', Buffer.from(shot2.result.data, 'base64'));

const state = await send('Runtime.evaluate', { expression:
  "JSON.stringify({canvases:document.querySelectorAll('canvas').length,title:document.title})",
  returnByValue: true }, 10000);
console.log('STATE ' + (state?.result?.result?.value || '?'));
console.log('=== NETWORK/CLOUD LOG LINES (' + logs.length + ') ===');
[...new Set(logs)].slice(0, 20).forEach(l => console.log('  ' + l));
ws.close(); chrome.kill(); await sleep(300); process.exit(0);
