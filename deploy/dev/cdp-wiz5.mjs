// Click 中国内地(大陆) then 下一步, and see what the third screen is.
import { spawn } from 'node:child_process';
import { mkdirSync, writeFileSync } from 'node:fs';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const PORT = 9408;
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1680,1050','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/profile-wiz5','about:blank'], { stdio: 'ignore' });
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
  const r = await send('Runtime.evaluate', { expression: expr, returnByValue: true, awaitPromise: true }, 25000);
  return r?.result?.result?.value ?? 'null';
}

// helper injected once: act on the wizard frame (the one narrower than 1000 showing 请选择)
const act = (body) => `(function(){
  for (var [k,v] of Module.wxwvViews) {
    var r=v.frame.getBoundingClientRect();
    if (v.frame.style.display==='none'||r.width<300) continue;
    var d; try{d=v.frame.contentDocument;}catch(e){continue;}
    if(!d||!d.body) continue;
    var txt=d.body.innerText;
    if(txt.indexOf('请选择登录区域')<0 && txt.indexOf('用户协议')<0 && txt.indexOf('安装向导')<0) continue;
    ${body}
  }
  return JSON.stringify({none:true});
})()`;

// Step 1: the welcome screen. Match on 开始, not on a region marker, because at this
// moment the frame still shows the welcome screen - the earlier version looked for
// 请选择登录区域 straight away and found nothing.
console.log('  start  ->', await ev(`(function(){
  for (var [k,v] of Module.wxwvViews) {
    var r=v.frame.getBoundingClientRect();
    if (v.frame.style.display==='none'||r.width<300) continue;
    var d; try{d=v.frame.contentDocument;}catch(e){continue;}
    if(!d||!d.body) continue;
    if(d.body.innerText.indexOf('开始')<0) continue;
    var a=d.querySelector('a.NormalBtn');
    if(a){a.click(); return JSON.stringify({clicked:'start', frame:k});}
  }
  return JSON.stringify({none:true});
})()`));
await sleep(4000);

// Step 2: region. Now the frame shows 请选择登录区域.
console.log('  region ->', await ev(act('var els=[...d.querySelectorAll("div.RegionItem")]; var t=els.find(function(e){return e.textContent.trim().indexOf("中国内地")>=0;}); if(t){t.click(); return JSON.stringify({picked:t.textContent.trim()});} return JSON.stringify({found:els.length});')));
await sleep(2000);
console.log('  next   ->', await ev(act('var els=[...d.querySelectorAll("div.NormalBtn")]; var t=els.find(function(e){return e.textContent.trim()==="下一步";}); if(t){t.click(); return JSON.stringify({clicked:"下一步"});} return JSON.stringify({btns:els.map(function(e){return e.textContent.trim();})});')));
await sleep(4000);

const state = await ev(`(function(){
  var out=[];
  for (var [k,v] of Module.wxwvViews) {
    var r=v.frame.getBoundingClientRect();
    if (v.frame.style.display==='none'||r.width<300) continue;
    var d; try{d=v.frame.contentDocument;}catch(e){continue;}
    if(!d||!d.body) continue;
    out.push({w:Math.round(r.width), t:d.body.innerText.replace(/\\s+/g,' ').slice(0,160)});
  }
  return JSON.stringify(out);
})()`);
console.log('=== AFTER REGION+NEXT ===');
console.log(state);
const shot = await send('Page.captureScreenshot', { format: 'png' }, 25000);
if (shot?.result?.data) { writeFileSync(OUT + '/wiz-step3.png', Buffer.from(shot.result.data, 'base64')); console.log('shot wiz-step3.png'); }
ws.close(); chrome.kill(); await sleep(300); process.exit(0);