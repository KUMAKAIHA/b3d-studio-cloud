// Is there a reachable slice path? Look for the bridge functions the port exposes,
// and for the 切片单盘 button the screenshot showed.
import { spawn } from 'node:child_process';
import { mkdirSync, writeFileSync } from 'node:fs';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const PORT = 9424;
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1680,1050','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/profile-api','about:blank'], { stdio: 'ignore' });
let dev = null;
for (let i = 0; i < 80; i++) { await sleep(500);
  try { const j = await (await fetch('http://127.0.0.1:' + PORT + '/json/version')).json();
        if (j.webSocketDebuggerUrl) { dev = j; break; } } catch {} }
if (!dev) { console.log('no chrome'); chrome.kill(); process.exit(1); }
const tab = await (await fetch('http://127.0.0.1:' + PORT + '/json/new?about:blank', { method: 'PUT' })).json();
const ws = new WebSocket(tab.webSocketDebuggerUrl);
await new Promise(r => ws.onopen = r);
let id = 0; const pend = new Map();
ws.onmessage = e => { const m = JSON.parse(e.data);
  if (m.id && pend.has(m.id)) { const f = pend.get(m.id); pend.delete(m.id); f(m); } };
const send = (m, p = {}, ms = 30000) => new Promise(res => { const i = ++id;
  const to = setTimeout(() => { pend.delete(i); res(null); }, ms);
  pend.set(i, r => { clearTimeout(to); res(r); });
  try { ws.send(JSON.stringify({ id: i, method: m, params: p })); } catch { clearTimeout(to); res(null); } });
await send('Runtime.enable'); await send('Page.enable');
send('Page.navigate', { url: 'https://192.168.100.211:8140/' });
await sleep(20000);

async function ev(expr, ms) {
  const r = await send('Runtime.evaluate', { expression: expr, returnByValue: true, awaitPromise: true }, ms || 30000);
  return r?.result?.result?.value ?? 'null';
}

// list every bridge function on window, so the slice entry is not guessed
const api = await ev(`(function(){
  var out = {};
  ['b3dSlice','b3dExportGcode','b3dLoadModel','b3dCloudLogin','b3dCloudStatus','b3dCloudVersion','b3dDoorCall','b3d_lan_incoming'].forEach(function(n){
    out[n] = typeof window[n];
  });
  out._exports = (Module && Module.asm) ? 'asm' : 'n/a';
  out._hasCcall = typeof Module._b3d_door_call;
  out._hasSliceExport = typeof Module._b3d_slice;
  var keys = [];
  for (var k in window) { if (/^b3d/i.test(k)) keys.push(k); }
  out._b3dKeys = keys;
  return JSON.stringify(out);
})()`);
console.log('=== BRIDGE API ===');
console.log(api);

// what does the door expose
const door = await ev(`(function(){
  if (typeof window.b3dDoorCall !== 'function') return 'no b3dDoorCall';
  try { return JSON.stringify(window.b3dDoorCall('list') ).slice(0,300); } catch(e) { return 'threw: ' + e.message; }
})()`);
console.log('=== DOOR ===');
console.log(door);

// find the slice button in the toolbar by looking for its title/aria
const tb = await ev(`(function(){
  var out = [];
  document.querySelectorAll('[title],[aria-label],button,div').forEach(function(el){
    var t = (el.getAttribute && (el.getAttribute('title')||el.getAttribute('aria-label'))) || (el.textContent||'').trim();
    if (!t || t.length > 20) return;
    if (!/切片|打印单盘|Slice|Print plate/i.test(t)) return;
    var r = el.getBoundingClientRect();
    if (r.width < 8) return;
    out.push({tag:el.tagName, cls:(el.className||'').toString().slice(0,26), t:t.slice(0,16), x:Math.round(r.x), y:Math.round(r.y), w:Math.round(r.width)});
  });
  return JSON.stringify(out.slice(0,10));
})()`);
console.log('=== SLICE BUTTONS (outside frames) ===');
console.log(tb);
ws.close(); chrome.kill(); await sleep(300); process.exit(0);