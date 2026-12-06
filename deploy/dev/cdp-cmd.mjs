// Send homepage_newproject over the script channel to open a project programmatically,
// instead of clicking a canvas button. This is the app's own command from login.js.
import { spawn } from 'node:child_process';
import { mkdirSync, writeFileSync } from 'node:fs';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const PORT = 9434;
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1680,1050','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/profile-cmd','about:blank'], { stdio: 'ignore' });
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

// wizard
const clickSel = (sel) => `(function(){for(var[k,v] of Module.wxwvViews){var r=v.frame.getBoundingClientRect();if(v.frame.style.display==='none'||r.width<300)continue;var d;try{d=v.frame.contentDocument;}catch(e){continue;}if(!d)continue;var el=d.querySelector(${JSON.stringify('S')});if(!el)continue;el.click();return 'ok';}return 'none';})()`.replace('"S"', JSON.stringify(sel));
async function w(sel, wait) { await ev(clickSel(sel)); await sleep(wait || 4000); }
await w('a.NormalBtn');
await w('div.RegionItem:nth-of-type(2)');
await w('div.NormalBtn');
await w('div.NormalBtn');
await w('div.NormalBtn');
await w('div.NormalBtn:last-of-type', 6000);

// send the app's own command from inside the homepage frame
const sent = await ev(`(function(){
  for (var [k,v] of Module.wxwvViews) {
    var r=v.frame.getBoundingClientRect();
    if (v.frame.style.display==='none'||r.width<300) continue;
    var w2; try { w2 = v.frame.contentWindow; } catch(e) { continue; }
    if (!w2 || !w2.wx || !w2.wx.postMessage) continue;
    w2.wx.postMessage(JSON.stringify({sequence_id: 1, command: 'homepage_newproject'}));
    return JSON.stringify({sent:true, frame:k});
  }
  return JSON.stringify({sent:false});
})()`);
console.log('  homepage_newproject -> ' + sent);
await sleep(14000);

const canvases = await ev(`JSON.stringify({n: document.querySelectorAll('canvas').length, biggest: (function(){var b=0;document.querySelectorAll('canvas').forEach(function(c){if(c.width*c.height>b)b=c.width*c.height;});return b;})()})`);
console.log('  canvases: ' + canvases);
const shot = await send('Page.captureScreenshot', { format: 'png' }, 25000);
if (shot?.result?.data) { writeFileSync(OUT + '/via-command.png', Buffer.from(shot.result.data, 'base64')); console.log('shot via-command.png'); }
ws.close(); chrome.kill(); await sleep(300); process.exit(0);