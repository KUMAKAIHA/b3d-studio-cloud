// The file picker's whole job is: write the bytes into MEMFS, return the names.
// So the same bytes can be placed there directly - no dialog, no user gesture.
// Then ask the app to open that path the way its own 打开项目 does.
import { spawn } from 'node:child_process';
import { mkdirSync, writeFileSync } from 'node:fs';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const PORT = 9430;
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1680,1050','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/profile-fs','about:blank'], { stdio: 'ignore' });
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
  const r = await send('Runtime.evaluate', { expression: expr, returnByValue: true, awaitPromise: true }, ms || 40000);
  return r?.result?.result?.value ?? 'null';
}

// is MEMFS reachable, and what is the upload dir?
const fsProbe = await ev(`(function(){
  var o = {hasFS: typeof FS, hasWrite: !!(Module && Module.FS && Module.FS.writeFile)};
  try { o.roots = FS.readdir('/'); } catch(e) { o.roots = 'err:'+e.message; }
  o.uploadDirs = [];
  try { o.uploadDirs = FS.readdir('/').filter(function(n){return /upload|bambu|tmp/i.test(n);}); } catch(e) {}
  return JSON.stringify(o);
})()`);
console.log('=== FS ===');
console.log(fsProbe);

// find the exact upload dir constant by reading the module string table
const dirs = await ev(`(function(){
  var out = [];
  try {
    var ls = FS.readdir('/');
    ls.forEach(function(d){
      try { var sub = FS.readdir('/'+d); out.push({dir:d, n:sub.length, sample:sub.slice(0,4)}); } catch(e){}
    });
  } catch(e) {}
  return JSON.stringify(out.slice(0,12));
})()`);
console.log('=== TOP DIRS ===');
console.log(dirs);
ws.close(); chrome.kill(); await sleep(300); process.exit(0);