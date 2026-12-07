// Does the wizard stay gone on the second load now? Same profile, two navigations,
// and watch whether IndexedDB fills up and whether the wizard reappears.
import { spawn } from 'node:child_process';
const TARGET = process.env.B3D_TARGET;
const TOK = process.env.B3D_TOK || '';
const PORT = 9516;
const sleep = ms => new Promise(r => setTimeout(r, ms));
const host = new URL(TARGET).hostname;
const PROF = 'C:/Users/Admin/AppData/Local/Temp/prof-persist-' + Date.now();
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1400,900','--remote-debugging-port=' + PORT, '--user-data-dir=' + PROF, 'about:blank'], { stdio: 'ignore' });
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
await send('Page.enable'); await send('Runtime.enable'); await send('Network.enable');
if (TOK) await send('Network.setCookie', { name: 'b3d_sid', value: TOK, domain: host, path: '/', secure: true });
const q = async (e) => { const r = await send('Runtime.evaluate', { expression: e, returnByValue: true, awaitPromise: true }, 40000); return r && r.result && r.result.result ? r.result.result.value : undefined; };
const dbs = async () => q('(async () => { try { const l = await indexedDB.databases(); return JSON.stringify(l.map(d => d.name)); } catch (e) { return "ERR " + e.message; } })()');

await send('Page.navigate', { url: TARGET });
await sleep(55000);
console.log('  load 1: canvases=' + await q('document.querySelectorAll(String.fromCharCode(99)+"anvas").length'));
console.log('          indexedDB=' + await dbs());
console.log('          home-folder-sync loaded: ' + await q('!!(window.b3dHome || document.querySelector("script[src*=home-folder-sync]"))'));
// Second load: if the sync layer works, the app should come up already configured.
await send('Page.reload', { ignoreCache: false });
await sleep(50000);
console.log('  load 2: canvases=' + await q('document.querySelectorAll(String.fromCharCode(99)+"anvas").length'));
console.log('          indexedDB=' + await dbs());
ws.close(); chrome.kill(); process.exit(0);