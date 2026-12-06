// Prove the browser can reach the official plugin over the deployed WebSocket.
// This runs IN the page (real Chrome, real wss, real nginx) - not in Node.
import { spawn } from 'node:child_process';
import { writeFileSync, mkdirSync } from 'node:fs';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const PORT = 9340;
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--use-angle=swiftshader','--window-size=1680,1050','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/profile7','about:blank'], { stdio: 'ignore' });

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
const send = (m, p = {}, ms = 20000) => new Promise(res => { const i = ++id;
  const t = setTimeout(() => { pend.delete(i); res(null); }, ms);
  pend.set(i, r => { clearTimeout(t); res(r); });
  try { ws.send(JSON.stringify({ id: i, method: m, params: p })); } catch { clearTimeout(t); res(null); } });
await send('Runtime.enable'); await send('Page.enable');
send('Page.navigate', { url: 'https://192.168.100.211:8100/' });
await sleep(12000);

// Run the cloud probe from inside the page origin: wss + same cert + real nginx.
const expr = `(async () => {
  const results = [];
  await new Promise(res => {
    let ws;
    try { ws = new WebSocket('wss://192.168.100.211:8100/cloud'); }
    catch (e) { results.push('construct failed: ' + e.message); return res(); }
    const want = ['version', 'is_login', 'host', 'server_connected'];
    let got = 0;
    ws.onopen = () => want.forEach((c, i) => ws.send(JSON.stringify({ id: String(i+1), cmd: c, payload: '' })));
    ws.onmessage = ev => {
      const m = JSON.parse(ev.data);
      results.push(JSON.stringify(m));
      if (m.type === 'reply' && ++got === want.length) { ws.close(); res(); }
    };
    ws.onerror = () => { results.push('WS ERROR'); res(); };
    setTimeout(() => { results.push('timeout'); try{ws.close();}catch{} ; res(); }, 12000);
  });
  return results.join('\\n');
})()`;
const r = await send('Runtime.evaluate', { expression: expr, awaitPromise: true, returnByValue: true }, 25000);
console.log('=== IN-PAGE CLOUD PROBE ===');
console.log(r?.result?.result?.value || JSON.stringify(r?.result || {}));
const shot = await send('Page.captureScreenshot', { format: 'png' }, 30000);
if (shot?.result?.data) { writeFileSync(OUT + '/cloud-probe.png', Buffer.from(shot.result.data, 'base64')); console.log('shot cloud-probe.png'); }
ws.close(); chrome.kill(); await sleep(300); process.exit(0);
