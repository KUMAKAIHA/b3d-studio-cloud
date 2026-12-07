// Six full page loads at once: does the HTTP layer hold up, and do the sessions stay separate?
// Earlier concurrency tests opened raw sockets to agentd; this one loads the actual app.
import { spawn } from 'node:child_process';
import { mkdirSync } from 'node:fs';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const PORT = 9458;
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1200,800','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/profile-conc','about:blank'], { stdio: 'ignore' });
let dev = null;
for (let i = 0; i < 80; i++) { await sleep(500);
  try { const j = await (await fetch('http://127.0.0.1:' + PORT + '/json/version')).json();
        if (j.webSocketDebuggerUrl) { dev = j; break; } } catch {} }
if (!dev) { console.log('no chrome'); chrome.kill(); process.exit(1); }

async function openTab(n) {
  const t = await (await fetch('http://127.0.0.1:' + PORT + '/json/new?about:blank', { method: 'PUT' })).json();
  const ws = new WebSocket(t.webSocketDebuggerUrl);
  await new Promise(r => ws.onopen = r);
  let id = 0; const pend = new Map();
  ws.onmessage = e => { const m = JSON.parse(e.data);
    if (m.id && pend.has(m.id)) { const f = pend.get(m.id); pend.delete(m.id); f(m); } };
  const send = (mth, p = {}, ms = 30000) => new Promise(res => { const i = ++id;
    const to = setTimeout(() => { pend.delete(i); res(null); }, ms);
    pend.set(i, r => { clearTimeout(to); res(r); });
    try { ws.send(JSON.stringify({ id: i, method: mth, params: p })); } catch { clearTimeout(to); res(null); } });
  await send('Runtime.enable'); await send('Page.enable');
  const t0 = Date.now();
  send('Page.navigate', { url: 'https://192.168.100.211:8140/' });
  return { ws, send, n, t0 };
}

const tabs = [];
for (let i = 0; i < 6; i++) { tabs.push(await openTab(i)); await sleep(300); }
console.log('  6 tabs navigating concurrently');
await sleep(30000);

for (const t of tabs) {
  const r = await t.send('Runtime.evaluate', {
    expression: '(0,eval)("typeof Module !== String.fromCharCode(117) && 1") === 1 ? (Module.wxwvViews ? Module.wxwvViews.size : -1) : -2',
    returnByValue: true }, 20000);
  const can = await t.send('Runtime.evaluate', {
    expression: 'document.querySelectorAll("canvas").length', returnByValue: true }, 15000);
  console.log('  tab ' + t.n + ': canvases=' + (can?.result?.result?.value ?? '?') + '  elapsed=' + Math.round((Date.now() - t.t0)/1000) + 's');
}

for (const t of tabs) { try { t.ws.close(); } catch (e) {} }
chrome.kill(); await sleep(300); process.exit(0);