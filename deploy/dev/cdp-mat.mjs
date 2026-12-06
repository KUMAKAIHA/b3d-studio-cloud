// The material screen has no 下一步/完成; list its actual buttons.
import { spawn } from 'node:child_process';
import { mkdirSync } from 'node:fs';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const PORT = 9414;
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1680,1050','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/profile-mat','about:blank'], { stdio: 'ignore' });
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

const clickIn = (markers, labels) => `(function(){
  var M=${JSON.stringify(markers)}, L=${JSON.stringify(labels)};
  for (var [k,v] of Module.wxwvViews) {
    var r=v.frame.getBoundingClientRect();
    if (v.frame.style.display==='none'||r.width<300) continue;
    var d; try{d=v.frame.contentDocument;}catch(e){continue;}
    if(!d||!d.body) continue;
    var txt=d.body.innerText, hit=false;
    for (var mi=0;mi<M.length;mi++){ if(txt.indexOf(M[mi])>=0){hit=true;break;} }
    if(!hit) continue;
    var els=[...d.querySelectorAll('a.NormalBtn, div.NormalBtn, button, a')];
    for (var i=0;i<els.length;i++){
      var el=els[i], t=(el.textContent||'').trim();
      for (var li=0;li<L.length;li++){
        if (t===L[li]) { var rr=el.getBoundingClientRect();
          if(rr.width<20||rr.height<12||rr.width>420) continue;
          el.click(); return JSON.stringify({clicked:t,x:Math.round(rr.x),y:Math.round(rr.y)}); }
      }
    }
    return JSON.stringify({noLabel:L});
  }
  return JSON.stringify({noFrame:M});
})()`;

async function step(n, m, l, w) { const r = await ev(clickIn(m, l)); console.log('  ' + n + ' -> ' + r); await sleep(w || 4000); }
await step('welcome', ['开始'], ['开始']);
await step('region', ['请选择登录区域'], ['中国内地(大陆)']);
await step('next', ['请选择登录区域'], ['下一步']);
await step('agree', ['使用条款'], ['同意']);
await step('printer', ['选择打印机'], ['下一步']);

// now list EVERY button on the material screen
const btns = await ev(`(function(){
  for (var [k,v] of Module.wxwvViews) {
    var r=v.frame.getBoundingClientRect();
    if (v.frame.style.display==='none'||r.width<300) continue;
    var d; try{d=v.frame.contentDocument;}catch(e){continue;}
    if(!d||!d.body) continue;
    if(d.body.innerText.indexOf('选择材料')<0) continue;
    var out=[];
    d.querySelectorAll('a.NormalBtn, div.NormalBtn, button, .Menu_Btn, [class*=Btn]').forEach(function(el){
      var t=(el.textContent||'').trim();
      var rr=el.getBoundingClientRect();
      if(rr.width<10||rr.height<8) return;
      out.push({cls:(el.className||'').toString().slice(0,30), t:t.slice(0,20), x:Math.round(rr.x), y:Math.round(rr.y), w:Math.round(rr.width)});
    });
    return JSON.stringify({frame:k, buttons:out});
  }
  return 'no material frame';
})()`);
console.log('=== MATERIAL SCREEN BUTTONS ===');
console.log(btns);
ws.close(); chrome.kill(); await sleep(300); process.exit(0);