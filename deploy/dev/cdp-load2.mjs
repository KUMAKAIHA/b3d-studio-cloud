// The command did not send because after opening a project every frame is hidden or
// narrow. Send into ANY frame that has wx, visible or not - the app receives script
// messages regardless of what is displayed.
import { spawn } from 'node:child_process';
import { mkdirSync, writeFileSync } from 'node:fs';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const PORT = 9438;
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1680,1050','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/profile-load2','about:blank'], { stdio: 'ignore' });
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

const clickSel = (sel) => `(function(){for(var[k,v] of Module.wxwvViews){var r=v.frame.getBoundingClientRect();if(v.frame.style.display==='none'||r.width<300)continue;var d;try{d=v.frame.contentDocument;}catch(e){continue;}if(!d)continue;var el=d.querySelector(${JSON.stringify('S')});if(!el)continue;el.click();return 'ok';}return 'none';})()`.replace('"S"', JSON.stringify(sel));
async function w(sel, wait) { await ev(clickSel(sel)); await sleep(wait || 4000); }
await w('a.NormalBtn'); await w('div.RegionItem:nth-of-type(2)'); await w('div.NormalBtn');
await w('div.NormalBtn'); await w('div.NormalBtn'); await w('div.NormalBtn:last-of-type', 6000);

// write the STL into MEMFS
const put = await ev(`(async function(){
  var dir='/home/web_user/Uploads';
  var r = await fetch('/testmodel/cube20.stl');
  var buf = new Uint8Array(await r.arrayBuffer());
  try { FS.mkdirTree(dir); } catch(e){}
  FS.writeFile(dir + '/cube20.stl', buf);
  return JSON.stringify({size: FS.stat(dir+'/cube20.stl').size});
})()`, 60000);
console.log('  memfs: ' + put);

// helper: send a command into ANY frame with wx, visible or not
const sendCmd = (obj) => `(function(){
  var msg = ${JSON.stringify('MSG')};
  var tried = [];
  for (var [k,v] of Module.wxwvViews) {
    var w2; try { w2 = v.frame.contentWindow; } catch(e) { tried.push(k+':x'); continue; }
    if (!w2 || !w2.wx || typeof w2.wx.postMessage !== 'function') { tried.push(k+':nowx'); continue; }
    try { w2.wx.postMessage(msg); return JSON.stringify({sent:true, frame:k}); } catch(e) { tried.push(k+':err'); }
  }
  return JSON.stringify({sent:false, tried:tried});
})()`.replace('"MSG"', JSON.stringify(JSON.stringify(obj)));

await ev(`(function(){for(var[k,v] of Module.wxwvViews){var w2;try{w2=v.frame.contentWindow;}catch(e){continue;}if(w2&&w2.wx){w2.wx.postMessage(JSON.stringify({sequence_id:1,command:'homepage_newproject'}));return 'ok';}}return 'no';})()`);
await sleep(14000);

console.log('  open recentfile -> ' + await ev(sendCmd({sequence_id:2, command:'homepage_open_recentfile', data:{path:'/home/web_user/Uploads/cube20.stl'}})));
await sleep(16000);

const c = await ev(`JSON.stringify({n: document.querySelectorAll('canvas').length, biggest:(function(){var b=0;document.querySelectorAll('canvas').forEach(function(x){var a=x.width*x.height;if(a>b)b=a;});return b;})()})`);
console.log('  canvases: ' + c);
const shot = await send('Page.captureScreenshot', { format: 'png' }, 25000);
if (shot?.result?.data) { writeFileSync(OUT + '/model2.png', Buffer.from(shot.result.data, 'base64')); console.log('shot model2.png'); }
ws.close(); chrome.kill(); await sleep(300); process.exit(0);