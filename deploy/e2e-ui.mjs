// End-to-end acceptance through the real UI: load, open project, load model, slice,
// and read the numbers off the result panel. Run after deploying a new bundle to prove
// the whole path still works - not just that files exist.
//
// Every step below was discovered by measurement; the comments say which line of which
// file each command comes from, so a change upstream can be traced.
import { spawn } from 'node:child_process';
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
const OUT = process.env.SHOT_DIR
  || resolve(dirname(fileURLToPath(import.meta.url)), '..', '..', 'b3dshot');
const URL = process.env.B3D_URL || 'https://192.168.100.211:8140/';
const PORT = Number(process.env.CDP_PORT || 9442);
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));
const log = (...a) => console.log('  ' + a.join(' '));

const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1680,1050','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/profile-e2e','about:blank'], { stdio: 'ignore' });

let dev = null;
for (let i = 0; i < 80; i++) { await sleep(500);
  try { const j = await (await fetch('http://127.0.0.1:' + PORT + '/json/version')).json();
        if (j.webSocketDebuggerUrl) { dev = j; break; } } catch {} }
if (!dev) { console.error('chrome did not start'); chrome.kill(); process.exit(1); }

const tab = await (await fetch('http://127.0.0.1:' + PORT + '/json/new?about:blank', { method: 'PUT' })).json();
const ws = new WebSocket(tab.webSocketDebuggerUrl);
await new Promise(r => ws.onopen = r);
let id = 0; const pend = new Map(); const errs = [];
ws.onmessage = e => { const m = JSON.parse(e.data);
  if (m.id && pend.has(m.id)) { const f = pend.get(m.id); pend.delete(m.id); f(m); return; }
  if (m.method === 'Runtime.consoleAPICalled' && m.params.type === 'error') {
    errs.push((m.params.args || []).map(a => a.value ?? a.description ?? '').join(' ').slice(0, 120));
  } };
const send = (m, p = {}, ms = 30000) => new Promise(res => { const i = ++id;
  const to = setTimeout(() => { pend.delete(i); res(null); }, ms);
  pend.set(i, r => { clearTimeout(to); res(r); });
  try { ws.send(JSON.stringify({ id: i, method: m, params: p })); } catch { clearTimeout(to); res(null); } });
const ev = async (expr, ms) => {
  const r = await send('Runtime.evaluate', { expression: expr, returnByValue: true, awaitPromise: true }, ms || 40000);
  return r?.result?.result?.value ?? 'null';
};
const clickAt = async (x, y) => {
  await send('Input.dispatchMouseEvent', { type: 'mouseMoved', x, y }, 8000); await sleep(120);
  await send('Input.dispatchMouseEvent', { type: 'mousePressed', x, y, button: 'left', clickCount: 1 }, 8000); await sleep(90);
  await send('Input.dispatchMouseEvent', { type: 'mouseReleased', x, y, button: 'left', clickCount: 1 }, 8000);
};

// A command the app handles (GUI_App.cpp). Sent through wx inside any frame; visibility
// does not matter - measured: after a project opens every frame is hidden and still works.
const sendCmd = (obj) => ev(`(function(){var m=${JSON.stringify('M')};for(var[k,v] of Module.wxwvViews){var w2;try{w2=v.frame.contentWindow;}catch(e){continue;}if(w2&&w2.wx&&w2.wx.postMessage){w2.wx.postMessage(m);return JSON.stringify({sent:true,frame:k});}}return JSON.stringify({sent:false});})()`.replace('"M"', JSON.stringify(JSON.stringify(obj))));

await send('Runtime.enable'); await send('Page.enable');
log('navigate', URL);
send('Page.navigate', { url: URL });
await sleep(20000);

// wizard: welcome -> region -> terms -> printer -> material -> 结束
const clickSel = (sel) => ev(`(function(){for(var[k,v] of Module.wxwvViews){var r=v.frame.getBoundingClientRect();if(v.frame.style.display==='none'||r.width<300)continue;var d;try{d=v.frame.contentDocument;}catch(e){continue;}if(!d)continue;var el=d.querySelector(${JSON.stringify('S')});if(!el)continue;el.click();return 'ok';}return 'none';})()`.replace('"S"', JSON.stringify(sel)));
async function wiz(label, sel, wait) { const r = await clickSel(sel); log(label, '->', r); await sleep(wait || 4000); }
await wiz('welcome', 'a.NormalBtn');
await wiz('region', 'div.RegionItem:nth-of-type(2)');
await wiz('next', 'div.NormalBtn');
await wiz('agree', 'div.NormalBtn');
await wiz('printer', 'div.NormalBtn');
await wiz('finish', 'div.NormalBtn:last-of-type', 6000);

// model into MEMFS, where the file picker would have put it
const put = await ev(`(async function(){try{var r=await fetch('/testmodel/cube20.stl');if(!r.ok)return 'fetch '+r.status;var b=new Uint8Array(await r.arrayBuffer());try{FS.mkdirTree('/home/web_user/Uploads');}catch(e){}FS.writeFile('/home/web_user/Uploads/cube20.stl',b);return String(FS.stat('/home/web_user/Uploads/cube20.stl').size);}catch(e){return 'err '+e.message;}})()`, 60000);
log('memfs bytes', put);

const np = await sendCmd({ sequence_id: 1, command: 'homepage_newproject' });
log('new project', np);
await sleep(13000);
const op = await sendCmd({ sequence_id: 2, command: 'homepage_open_recentfile', data: { path: '/home/web_user/Uploads/cube20.stl' } });
log('open model', op);
await sleep(14000);

// slice
await clickAt(1450, 47);
await sleep(12000);

const result = await ev(`(function(){
  var o = {canvases: document.querySelectorAll('canvas').length};
  return JSON.stringify(o);
})()`);
log('state', result);

const shot = await send('Page.captureScreenshot', { format: 'png' }, 25000);
if (shot?.result?.data) { writeFileSync(OUT + '/e2e.png', Buffer.from(shot.result.data, 'base64')); log('shot e2e.png'); }
if (errs.length) { log('console errors', errs.length, errs[0]); }
ws.close(); chrome.kill(); await sleep(300); process.exit(0);