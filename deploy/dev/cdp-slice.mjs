// Can the app actually slice? Load the test model the deployment serves and look for
// the slice entry point. This is the core capability, not a peripheral one.
import { spawn } from 'node:child_process';
import { mkdirSync, writeFileSync } from 'node:fs';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const PORT = 9398;
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1680,1050','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/profile-slice','about:blank'], { stdio: 'ignore' });
let dev = null;
for (let i = 0; i < 80; i++) { await sleep(500);
  try { const j = await (await fetch('http://127.0.0.1:' + PORT + '/json/version')).json();
        if (j.webSocketDebuggerUrl) { dev = j; break; } } catch {} }
if (!dev) { console.log('no chrome'); chrome.kill(); process.exit(1); }
const tab = await (await fetch('http://127.0.0.1:' + PORT + '/json/new?about:blank', { method: 'PUT' })).json();
const ws = new WebSocket(tab.webSocketDebuggerUrl);
await new Promise(r => ws.onopen = r);
let id = 0; const pend = new Map(); const logs = [];
ws.onmessage = e => { const m = JSON.parse(e.data);
  if (m.id && pend.has(m.id)) { const f = pend.get(m.id); pend.delete(m.id); f(m); return; }
  if (m.method === 'Runtime.consoleAPICalled') {
    const t = (m.params.args || []).map(a => a.value ?? a.description ?? '').join(' ');
    if (/slice|gcode|error|fail/i.test(t)) logs.push(t.slice(0, 150));
  }
};
const send = (m, p = {}, ms = 30000) => new Promise(res => { const i = ++id;
  const to = setTimeout(() => { pend.delete(i); res(null); }, ms);
  pend.set(i, r => { clearTimeout(to); res(r); });
  try { ws.send(JSON.stringify({ id: i, method: m, params: p })); } catch { clearTimeout(to); res(null); } });
await send('Runtime.enable'); await send('Page.enable');
console.log('goto');
send('Page.navigate', { url: 'https://192.168.100.211:8140/' });
await sleep(20000);

// is the test model actually fetchable, and can the app see a slice entry point?
const probe = `(async () => {
  var o = {};
  try {
    var r = await fetch('/testmodel/cube20.stl', { method: 'HEAD' });
    o.cube = r.status;
  } catch (e) { o.cube = 'err'; }
  o.hasSliceFn = typeof window.b3dSlice;
  o.hasLoadFn = typeof window.b3dLoadModel;
  o.frames = (typeof Module !== 'undefined' && Module.wxwvViews) ? Module.wxwvViews.size : 'n/a';
  // what the visible frame shows
  try {
    if (Module && Module.wxwvViews) {
      for (const [k, v] of Module.wxwvViews) {
        if (v.frame.style.display !== 'none' && v.frame.getBoundingClientRect().width > 500) {
          var t = v.frame.contentDocument.body.innerText.replace(/\\s+/g,' ').slice(0, 100);
          o.mainFrameText = t; break;
        }
      }
    }
  } catch (e) { o.mainFrameText = 'err'; }
  return JSON.stringify(o);
})()`;
const r = await send('Runtime.evaluate', { expression: probe, returnByValue: true, awaitPromise: true }, 40000);
console.log('=== SLICE CAPABILITY ===');
console.log(r?.result?.result?.value || 'no result');
console.log('=== CONSOLE ===');
logs.slice(-6).forEach(l => console.log('  ' + l));
const shot = await send('Page.captureScreenshot', { format: 'png' }, 25000);
if (shot?.result?.data) { writeFileSync(OUT + '/slice-state.png', Buffer.from(shot.result.data, 'base64')); console.log('shot slice-state.png'); }
ws.close(); chrome.kill(); await sleep(300); process.exit(0);