// Slice the loaded cube. The button is canvas-drawn, so click its coordinates and then
// check for a real outcome: G-code produced, or the preview tab populated.
import { spawn } from 'node:child_process';
import { mkdirSync, writeFileSync } from 'node:fs';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const PORT = 9440;
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1680,1050','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/profile-slice3','about:blank'], { stdio: 'ignore' });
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

async function mouseClick(x, y) {
  await send('Input.dispatchMouseEvent', { type: 'mouseMoved', x, y }, 8000);
  await sleep(120);
  await send('Input.dispatchMouseEvent', { type: 'mousePressed', x, y, button: 'left', clickCount: 1 }, 8000);
  await sleep(90);
  await send('Input.dispatchMouseEvent', { type: 'mouseReleased', x, y, button: 'left', clickCount: 1 }, 8000);
}

const clickSel = (sel) => `(function(){for(var[k,v] of Module.wxwvViews){var r=v.frame.getBoundingClientRect();if(v.frame.style.display==='none'||r.width<300)continue;var d;try{d=v.frame.contentDocument;}catch(e){continue;}if(!d)continue;var el=d.querySelector(${JSON.stringify('S')});if(!el)continue;el.click();return 'ok';}return 'none';})()`.replace('"S"', JSON.stringify(sel));
async function w(sel, wait) { await ev(clickSel(sel)); await sleep(wait || 4000); }
await w('a.NormalBtn'); await w('div.RegionItem:nth-of-type(2)'); await w('div.NormalBtn');
await w('div.NormalBtn'); await w('div.NormalBtn'); await w('div.NormalBtn:last-of-type', 6000);

// write model, open project, load model
await ev(`(async function(){var r=await fetch('/testmodel/cube20.stl');var b=new Uint8Array(await r.arrayBuffer());try{FS.mkdirTree('/home/web_user/Uploads');}catch(e){}FS.writeFile('/home/web_user/Uploads/cube20.stl',b);return 'w';})()`, 60000);
const anyFrame = (obj) => `(function(){var m=${JSON.stringify('M')};for(var[k,v] of Module.wxwvViews){var w2;try{w2=v.frame.contentWindow;}catch(e){continue;}if(w2&&w2.wx){w2.wx.postMessage(m);return JSON.stringify({sent:true,frame:k});}}return JSON.stringify({sent:false});})()`.replace('"M"', JSON.stringify(JSON.stringify(obj)));
await ev(anyFrame({sequence_id:1, command:'homepage_newproject'}));
await sleep(13000);
await ev(anyFrame({sequence_id:2, command:'homepage_open_recentfile', data:{path:'/home/web_user/Uploads/cube20.stl'}}));
await sleep(14000);
console.log('  model loaded, canvases: ' + await ev(`document.querySelectorAll('canvas').length`));

// slice button sits near the top-right; from the screenshot of the loaded plate it is
// around x=1450, y=47 at 1664 wide.
console.log('=== CLICK SLICE ===');
await mouseClick(1450, 47);
await sleep(12000);

// look for evidence of slicing: a gcode blob in MEMFS, or the preview tab active
const evidence = await ev(`(function(){
  var o = {};
  var found = [];
  function walk(p, d) {
    if (d > 3) return;
    var list; try { list = FS.readdir(p); } catch(e) { return; }
    for (var i=0;i<list.length;i++){
      var n = list[i];
      if (n === '.' || n === '..') continue;
      var full = p + '/' + n;
      if (/\.gcode|\.3mf/i.test(n)) found.push(full);
      try { if (FS.isDir(FS.stat(full).mode)) walk(full, d+1); } catch(e){}
    }
  }
  try { walk('/tmp', 0); walk('/home', 0); walk('/bambu', 0); } catch(e) {}
  o.gcodeFiles = found.slice(0,6);
  o.canvases = document.querySelectorAll('canvas').length;
  return JSON.stringify(o);
})()`);
console.log('  evidence: ' + evidence);
const shot = await send('Page.captureScreenshot', { format: 'png' }, 25000);
if (shot?.result?.data) { writeFileSync(OUT + '/sliced.png', Buffer.from(shot.result.data, 'base64')); console.log('shot sliced.png'); }
ws.close(); chrome.kill(); await sleep(300); process.exit(0);