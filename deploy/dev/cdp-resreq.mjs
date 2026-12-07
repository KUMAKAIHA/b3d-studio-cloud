// Is the on-disk resources/ tree ever served over HTTP, or does everything come from MEMFS?
// Open a project, open several wxWebView pages, and watch the access log for /resources.
import { spawn } from 'node:child_process';
import { mkdirSync } from 'node:fs';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const PORT = 9456;
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1400,900','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/profile-res','about:blank'], { stdio: 'ignore' });
let dev = null;
for (let i = 0; i < 80; i++) { await sleep(500);
  try { const j = await (await fetch('http://127.0.0.1:' + PORT + '/json/version')).json();
        if (j.webSocketDebuggerUrl) { dev = j; break; } } catch {} }
if (!dev) { console.log('no chrome'); chrome.kill(); process.exit(1); }
const tab = await (await fetch('http://127.0.0.1:' + PORT + '/json/new?about:blank', { method: 'PUT' })).json();
const ws = new WebSocket(tab.webSocketDebuggerUrl);
await new Promise(r => ws.onopen = r);
let id = 0; const pend = new Map(); const reqs = [];
ws.onmessage = e => { const m = JSON.parse(e.data);
  if (m.id && pend.has(m.id)) { const f = pend.get(m.id); pend.delete(m.id); f(m); return; }
  if (m.method === 'Network.requestWillBeSent') {
    const u = m.params.request.url;
    if (/\/resources\/|\/bambu\/resources\//.test(u)) reqs.push(u.replace('https://192.168.100.211:8140',''));
  } };
const send = (m, p = {}, ms = 30000) => new Promise(res => { const i = ++id;
  const to = setTimeout(() => { pend.delete(i); res(null); }, ms);
  pend.set(i, r => { clearTimeout(to); res(r); });
  try { ws.send(JSON.stringify({ id: i, method: m, params: p })); } catch { clearTimeout(to); res(null); } });
await send('Runtime.enable'); await send('Page.enable'); await send('Network.enable');
send('Page.navigate', { url: 'https://192.168.100.211:8140/' });
await sleep(24000);

const ev = async (expr, ms) => {
  const r = await send('Runtime.evaluate', { expression: expr, returnByValue: true, awaitPromise: true }, ms || 30000);
  const v = r?.result?.result?.value;
  return typeof v === 'string' ? v : JSON.stringify(v);
};
// open a project to make the plater load its wxWebView pages
await ev(`(function(){for(var[k,v] of Module.wxwvViews){var w2;try{w2=v.frame.contentWindow;}catch(e){continue;}if(w2&&w2.wx){w2.wx.postMessage(JSON.stringify({sequence_id:1,command:'homepage_newproject'}));return 'ok';}}return 'no';})()`);
await sleep(16000);

console.log('  HTTP requests for /resources: ' + reqs.length);
reqs.slice(0, 6).forEach(u => console.log('    ' + u.slice(0, 90)));
ws.close(); chrome.kill(); await sleep(300); process.exit(0);