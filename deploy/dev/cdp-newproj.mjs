// Click 创建一个新项目 to reach the plater, then report what the workspace contains.
import { spawn } from 'node:child_process';
import { mkdirSync, writeFileSync } from 'node:fs';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const PORT = 9418;
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1680,1050','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/profile-new','about:blank'], { stdio: 'ignore' });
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

const clickText = (label) => `(function(){
  for (var [k,v] of Module.wxwvViews) {
    var r=v.frame.getBoundingClientRect();
    if (v.frame.style.display==='none'||r.width<300) continue;
    var d; try{d=v.frame.contentDocument;}catch(e){continue;}
    if(!d||!d.body) continue;
    var els=[...d.querySelectorAll('a, div, span')];
    for (var i=0;i<els.length;i++){
      var el=els[i], t=(el.textContent||'').trim();
      if(t.indexOf(${JSON.stringify('X')})<0) continue;
      if(t.length>30) continue;
      var rr=el.getBoundingClientRect();
      if(rr.width<20||rr.height<12||rr.width>450) continue;
      el.click(); return JSON.stringify({clicked:t,x:Math.round(rr.x)});
    }
  }
  return JSON.stringify({noText:${JSON.stringify('X')}});
})()`.replace('"X"', JSON.stringify(label));

async function step(n, l, w) { const r = await ev(clickText(l)); console.log('  ' + n + ' -> ' + r); await sleep(w || 4000); }
await step('welcome', '开始');
await step('region', '中国内地(大陆)');
await step('next', '下一步');
await step('agree', '同意');
await step('printerNext', '下一步');
await step('finish', '结束', 6000);
await step('newProject', '创建一个新项目', 12000);

const s = await ev(`(function(){var out=[];for(var[k,v] of Module.wxwvViews){var r=v.frame.getBoundingClientRect();if(v.frame.style.display==='none'||r.width<300)continue;var d;try{d=v.frame.contentDocument;}catch(e){continue;}if(!d||!d.body)continue;out.push({w:Math.round(r.width),t:d.body.innerText.replace(/\\s+/g,' ').slice(0,230)});}return JSON.stringify(out);})()`);
console.log('=== WORKSPACE ===');
console.log(s);
console.log('  b3dSlice:', await ev('typeof window.b3dSlice'));
const shot = await send('Page.captureScreenshot', { format: 'png' }, 25000);
if (shot?.result?.data) { writeFileSync(OUT + '/plater3.png', Buffer.from(shot.result.data, 'base64')); console.log('shot plater3.png'); }
ws.close(); chrome.kill(); await sleep(300); process.exit(0);