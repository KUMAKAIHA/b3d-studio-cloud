// The slice action is a UI action, not a JS API. Find the toolbar button inside the
// app by its drawn position: the screenshot showed 切片单盘 at the far right top.
import { spawn } from 'node:child_process';
import { mkdirSync, writeFileSync } from 'node:fs';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const PORT = 9426;
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1680,1050','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/profile-sm','about:blank'], { stdio: 'ignore' });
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

const clickSel = (sel) => `(function(){for(var[k,v] of Module.wxwvViews){var r=v.frame.getBoundingClientRect();if(v.frame.style.display==='none'||r.width<300)continue;var d;try{d=v.frame.contentDocument;}catch(e){continue;}if(!d)continue;var el=d.querySelector(${JSON.stringify('S')});if(!el)continue;el.click();return 'ok';}return 'none';})()`.replace('"S"', JSON.stringify(sel));
async function w(sel, wait) { const r = await ev(clickSel(sel)); console.log('  ' + sel + ' -> ' + r); await sleep(wait || 4000); }
await w('a.NormalBtn');
await w('div.RegionItem:nth-of-type(2)');
await w('div.NormalBtn');
await w('div.NormalBtn');
await w('div.NormalBtn');
await w('div.NormalBtn:last-of-type', 6000);
await ev(`(function(){for(var[k,v] of Module.wxwvViews){var r=v.frame.getBoundingClientRect();if(v.frame.style.display==='none'||r.width<300)continue;var d;try{d=v.frame.contentDocument;}catch(e){continue;}var el=d&&d.querySelector('div.Menu_Btn.Btn_Green');if(el){el.click();return 'ok';}}return 'no';})()`);
await sleep(16000);

// the toolbar is drawn into the main canvas; the 切片单盘 control is an element in the
// page at roughly x=1420..1560, y=40..60 per the screenshot. Enumerate what is there.
const hits = await ev(`(function(){
  var out = [];
  var nodes = document.querySelectorAll('div, button, a, span');
  for (var i=0;i<nodes.length;i++){
    var el=nodes[i], r=el.getBoundingClientRect();
    if (r.y < 20 || r.y > 70) continue;
    if (r.x < 1300 || r.width < 10 || r.height < 10) continue;
    var t=(el.textContent||'').trim();
    if (t.length > 16) continue;
    out.push({tag:el.tagName, cls:(el.className||'').toString().slice(0,30), t:t, x:Math.round(r.x), y:Math.round(r.y), w:Math.round(r.width), h:Math.round(r.height)});
  }
  return JSON.stringify(out);
})()`);
console.log('=== TOP-RIGHT CONTROLS ===');
console.log(hits);
const shot = await send('Page.captureScreenshot', { format: 'png' }, 25000);
if (shot?.result?.data) { writeFileSync(OUT + '/plater-api.png', Buffer.from(shot.result.data, 'base64')); console.log('shot'); }
ws.close(); chrome.kill(); await sleep(300); process.exit(0);