// Reach the plater by selecting on class, not text: the outer div carries the same
// text as the button and swallowed the click twice.
import { spawn } from 'node:child_process';
import { mkdirSync, writeFileSync } from 'node:fs';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const PORT = 9420;
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1680,1050','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/profile-plater','about:blank'], { stdio: 'ignore' });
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

async function ev(expr) {
  const r = await send('Runtime.evaluate', { expression: expr, returnByValue: true, awaitPromise: true }, 30000);
  return r?.result?.result?.value ?? 'null';
}

// click by CSS selector inside any visible frame
const clickSel = (sel) => `(function(){
  for (var [k,v] of Module.wxwvViews) {
    var r=v.frame.getBoundingClientRect();
    if (v.frame.style.display==='none'||r.width<300) continue;
    var d; try{d=v.frame.contentDocument;}catch(e){continue;}
    if(!d) continue;
    var el=d.querySelector(${JSON.stringify('SEL')});
    if(!el) continue;
    var rr=el.getBoundingClientRect();
    el.click();
    return JSON.stringify({frame:k, sel:${JSON.stringify('SEL')}, x:Math.round(rr.x), w:Math.round(rr.width), t:(el.textContent||'').trim().slice(0,20)});
  }
  return JSON.stringify({noSel:${JSON.stringify('SEL')}});
})()`.replace('"SEL"', JSON.stringify(sel));

// wizard first
async function w(n, sel, wait) { const r = await ev(clickSel(sel)); console.log('  ' + n + ' -> ' + r); await sleep(wait || 4000); }
await w('start', 'a.NormalBtn');
await w('regionChina', 'div.RegionItem:nth-of-type(2)');
await w('next', 'div.NormalBtn');
await w('agree', 'div.NormalBtn');
await w('printerNext', 'div.NormalBtn');
await w('finish', 'div.NormalBtn:last-of-type', 6000);

// the plater: click the green new-project button by class
console.log('=== CLICK NEW PROJECT (Btn_Green) ===');
const np = await ev(`(function(){
  for (var [k,v] of Module.wxwvViews) {
    var r=v.frame.getBoundingClientRect();
    if (v.frame.style.display==='none'||r.width<300) continue;
    var d; try{d=v.frame.contentDocument;}catch(e){continue;}
    if(!d) continue;
    var el=d.querySelector('div.Menu_Btn.Btn_Green');
    if(!el) continue;
    var rr=el.getBoundingClientRect();
    el.click();
    return JSON.stringify({frame:k, x:Math.round(rr.x), w:Math.round(rr.width), t:(el.textContent||'').trim()});
  }
  return 'no Btn_Green';
})()`);
console.log('  ' + np);
await sleep(15000);

const s = await ev(`(function(){var out=[];for(var[k,v] of Module.wxwvViews){var r=v.frame.getBoundingClientRect();if(v.frame.style.display==='none'||r.width<300)continue;var d;try{d=v.frame.contentDocument;}catch(e){continue;}if(!d||!d.body)continue;out.push({w:Math.round(r.width),t:d.body.innerText.replace(/\\s+/g,' ').slice(0,260)});}return JSON.stringify(out);})()`);
console.log('=== WORKSPACE ===');
console.log(s);
const shot = await send('Page.captureScreenshot', { format: 'png' }, 25000);
if (shot?.result?.data) { writeFileSync(OUT + '/plater4.png', Buffer.from(shot.result.data, 'base64')); console.log('shot plater4.png'); }
ws.close(); chrome.kill(); await sleep(300); process.exit(0);