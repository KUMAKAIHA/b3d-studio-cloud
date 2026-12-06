// The plater is up. Load the served test model and slice it, in the real UI.
import { spawn } from 'node:child_process';
import { mkdirSync, writeFileSync } from 'node:fs';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const PORT = 9422;
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1680,1050','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/profile-slice2','about:blank'], { stdio: 'ignore' });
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
    if (/slice|gcode|plate|loading|error/i.test(t)) logs.push(t.slice(0, 140));
  } };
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

// wizard
const clickSel = (sel) => `(function(){for(var[k,v] of Module.wxwvViews){var r=v.frame.getBoundingClientRect();if(v.frame.style.display==='none'||r.width<300)continue;var d;try{d=v.frame.contentDocument;}catch(e){continue;}if(!d)continue;var el=d.querySelector(${JSON.stringify('S')});if(!el)continue;el.click();return JSON.stringify({frame:k,t:(el.textContent||'').trim().slice(0,16)});}return JSON.stringify({noSel:${JSON.stringify('S')}});})()`.replace('"S"', JSON.stringify(sel));
async function w(n, sel, wait) { const r = await ev(clickSel(sel)); console.log('  ' + n + ' -> ' + r); await sleep(wait || 4000); }
await w('start', 'a.NormalBtn');
await w('regionChina', 'div.RegionItem:nth-of-type(2)');
await w('next', 'div.NormalBtn');
await w('agree', 'div.NormalBtn');
await w('printerNext', 'div.NormalBtn');
await w('finish', 'div.NormalBtn:last-of-type', 6000);

// new project -> plater
await ev(`(function(){for(var[k,v] of Module.wxwvViews){var r=v.frame.getBoundingClientRect();if(v.frame.style.display==='none'||r.width<300)continue;var d;try{d=v.frame.contentDocument;}catch(e){continue;}var el=d&&d.querySelector('div.Menu_Btn.Btn_Green');if(el){el.click();return 'ok';}}return 'no';})()`);
await sleep(16000);

// the plater frame is gone from wxwvViews, so look at the canvas and the app state
const st = await ev(`(function(){
  var o = {views: Module.wxwvViews.size, canvases: document.querySelectorAll('canvas').length};
  o.gcodeExport = typeof window.b3dExportGcode;
  o.sliceFn = typeof window.b3dSlice;
  o.plateLabel = (document.body.innerText.match(/准备|预览|设备|校准/g) || []).join(',');
  return JSON.stringify(o);
})()`);
console.log('=== APP STATE ===');
console.log(st);

// try the app menu: 文件 -> 导入 model, via HandleStudio if available
const menu = await ev(`(function(){
  var out = [];
  document.querySelectorAll('canvas').forEach(function(c,i){ out.push({i:i, w:c.width, h:c.height}); });
  return JSON.stringify(out);
})()`);
console.log('=== CANVASES ===');
console.log(menu);
console.log('=== CONSOLE ===');
logs.slice(-6).forEach(l => console.log('  ' + l));
const shot = await send('Page.captureScreenshot', { format: 'png' }, 25000);
if (shot?.result?.data) { writeFileSync(OUT + '/plater-live.png', Buffer.from(shot.result.data, 'base64')); console.log('shot plater-live.png'); }
ws.close(); chrome.kill(); await sleep(300); process.exit(0);