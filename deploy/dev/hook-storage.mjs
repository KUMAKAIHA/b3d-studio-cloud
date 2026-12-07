// Hook localStorage.setItem before the page runs, and record the calling script.
// That answers 'who writes b3d-projects-bambu' without guessing which file to fetch.
import { spawn } from 'node:child_process';
const TARGET = 'https://slicers.boolean3d.com/bambu/2.09.02.62-24/';
const PORT = 9514;
const sleep = ms => new Promise(r => setTimeout(r, ms));
const PROF = 'C:/Users/Admin/AppData/Local/Temp/prof-hook-' + Date.now();
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--remote-debugging-port=' + PORT, '--user-data-dir=' + PROF, 'about:blank'], { stdio: 'ignore' });
let dev = null;
for (let i = 0; i < 80; i++) { await sleep(500);
  try { const j = await (await fetch('http://127.0.0.1:' + PORT + '/json/version')).json();
        if (j.webSocketDebuggerUrl) { dev = j; break; } } catch {} }
const tab = await (await fetch('http://127.0.0.1:' + PORT + '/json/new?about:blank', { method: 'PUT' })).json();
const ws = new WebSocket(tab.webSocketDebuggerUrl);
await new Promise(r => ws.onopen = r);
let id = 0; const pend = new Map();
ws.onmessage = e => { const m = JSON.parse(e.data); if (m.id && pend.has(m.id)) { const f = pend.get(m.id); pend.delete(m.id); f(m); } };
const send = (m, p = {}, ms = 60000) => new Promise(res => { const i = ++id;
  const to = setTimeout(() => { pend.delete(i); res(null); }, ms);
  pend.set(i, r => { clearTimeout(to); res(r); });
  try { ws.send(JSON.stringify({ id: i, method: m, params: p })); } catch { clearTimeout(to); res(null); } });
await send('Page.enable'); await send('Runtime.enable');
// Install the hook on every new document, before page scripts run.
await send('Page.addScriptToEvaluateOnNewDocument', { source: `
  (function () {
    window.__b3dWrites = [];
    var orig = Storage.prototype.setItem;
    Storage.prototype.setItem = function (k, v) {
      try {
        var st = (new Error()).stack || '';
        window.__b3dWrites.push({ k: k, from: st.split('\\n').slice(2, 5).join(' | ').slice(0, 220) });
      } catch (e) {}
      return orig.apply(this, arguments);
    };
  })();
` });
const q = async (e) => { const r = await send('Runtime.evaluate', { expression: e, returnByValue: true, awaitPromise: true }, 30000); return r && r.result && r.result.result ? r.result.result.value : undefined; };
send('Page.navigate', { url: TARGET });
await sleep(45000);
console.log('  writes recorded: ' + await q('JSON.stringify((window.__b3dWrites||[]).map(w=>w.k))'));
const detail = await q('JSON.stringify((window.__b3dWrites||[]).slice(0,4), null, 1)');
console.log(String(detail).slice(0, 1400));
ws.close(); chrome.kill(); process.exit(0);