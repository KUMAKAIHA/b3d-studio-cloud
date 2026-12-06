// Can a real browser actually open Bambu's sign-in page from this network?
// curl got 403; that may just be a missing user agent. Settle it with Chrome.
import { spawn } from 'node:child_process';
import { writeFileSync, mkdirSync } from 'node:fs';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const PORT = 9352;
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));

const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1280,900','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/profile13','about:blank'], { stdio: 'ignore' });
let dev = null;
for (let i = 0; i < 80; i++) { await sleep(500);
  try { const j = await (await fetch('http://127.0.0.1:' + PORT + '/json/version')).json();
        if (j.webSocketDebuggerUrl) { dev = j; break; } } catch {} }
if (!dev) { chrome.kill(); process.exit(1); }

const tab = await (await fetch('http://127.0.0.1:' + PORT + '/json/new?about:blank', { method: 'PUT' })).json();
const ws = new WebSocket(tab.webSocketDebuggerUrl);
await new Promise(r => ws.onopen = r);
let id = 0; const pend = new Map(); const seen = [];
ws.onmessage = e => {
  const m = JSON.parse(e.data);
  if (m.id && pend.has(m.id)) { const f = pend.get(m.id); pend.delete(m.id); f(m); return; }
  if (m.method === 'Network.responseReceived') {
    const u = m.params.response.url;
    if (u.includes('bambulab')) seen.push(m.params.response.status + '  ' + u.slice(0, 110));
  }
};
const send = (m, p = {}, ms = 30000) => new Promise(res => { const i = ++id;
  const t = setTimeout(() => { pend.delete(i); res(null); }, ms);
  pend.set(i, r => { clearTimeout(t); res(r); });
  try { ws.send(JSON.stringify({ id: i, method: m, params: p })); } catch { clearTimeout(t); res(null); } });
await send('Runtime.enable'); await send('Page.enable'); await send('Network.enable');

for (const url of ['https://bambulab.cn/sign-in', 'https://bambulab.cn/zh/sign-in']) {
  seen.length = 0;
  console.log('\n=== ' + url + ' ===');
  send('Page.navigate', { url });
  await sleep(12000);
  const st = await send('Runtime.evaluate', { expression:
    "JSON.stringify({url:location.href.slice(0,90),title:document.title,bodyLen:document.body?document.body.innerText.length:0,snippet:(document.body?document.body.innerText:'').slice(0,120)})",
    returnByValue: true }, 10000);
  console.log('  ' + (st?.result?.result?.value || '?'));
  seen.slice(0, 5).forEach(s => console.log('  net ' + s));
  const shot = await send('Page.captureScreenshot', { format: 'png' }, 20000);
  if (shot?.result?.data) {
    const n = url.includes('/zh/') ? 'signin-zh.png' : 'signin.png';
    writeFileSync(OUT + '/' + n, Buffer.from(shot.result.data, 'base64'));
    console.log('  shot ' + n);
  }
}
ws.close(); chrome.kill(); await sleep(300); process.exit(0);
