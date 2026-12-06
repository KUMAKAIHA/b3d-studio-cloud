// The last wizard screen says 结束, not 下一步. Finish it and see the plater.
import { spawn } from 'node:child_process';
import { mkdirSync, writeFileSync } from 'node:fs';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const PORT = 9416;
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1680,1050','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/profile-fin','about:blank'], { stdio: 'ignore' });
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

// click any element whose exact text matches, within a frame that has the marker
const click = (marker, label) => `(function(){
  for (var [k,v] of Module.wxwvViews) {
    var r=v.frame.getBoundingClientRect();
    if (v.frame.style.display==='none'||r.width<300) continue;
    var d; try{d=v.frame.contentDocument;}catch(e){continue;}
    if(!d||!d.body) continue;
    if(d.body.innerText.indexOf(${JSON.stringify('MARKER')})<0) continue;
    var els=[...d.querySelectorAll('a, div, span, button')];
    for (var i=0;i<els.length;i++){
      var el=els[i], t=(el.textContent||'').trim();
      if(t!==${JSON.stringify('LABEL')}) continue;
      var rr=el.getBoundingClientRect();
      if(rr.width<20||rr.height<12||rr.width>420) continue;
      el.click(); return JSON.stringify({clicked:t,x:Math.round(rr.x)});
    }
    return JSON.stringify({noLabel:${JSON.stringify('LABEL')}});
  }
  return JSON.stringify({noFrame:${JSON.stringify('MARKER')}});
})()`.replace('"MARKER"', JSON.stringify(marker)).replace('"LABEL"', JSON.stringify(label));

async function step(n, m, l, w) { const r = await ev(click(m, l)); console.log('  ' + n + ' -> ' + r); await sleep(w || 4000); }
await step('welcome', '开始', '开始');
// region may already be defaulted; try it but tolerate a miss
await step('region', '请选择登录区域', '中国内地(大陆)');
await step('next', '请选择登录区域', '下一步');
await step('agree', '使用条款', '同意');
await step('printer', '选择打印机', '下一步');
await step('finish', '选择材料', '结束', 8000);

const s = await ev(`(function(){var out=[];for(var[k,v] of Module.wxwvViews){var r=v.frame.getBoundingClientRect();if(v.frame.style.display==='none'||r.width<300)continue;var d;try{d=v.frame.contentDocument;}catch(e){continue;}if(!d||!d.body)continue;out.push({w:Math.round(r.width),t:d.body.innerText.replace(/\\s+/g,' ').slice(0,180)});}return JSON.stringify(out);})()`);
console.log('=== AFTER FINISH ===');
console.log(s);
const shot = await send('Page.captureScreenshot', { format: 'png' }, 25000);
if (shot?.result?.data) { writeFileSync(OUT + '/plater2.png', Buffer.from(shot.result.data, 'base64')); console.log('shot plater2.png'); }
ws.close(); chrome.kill(); await sleep(300); process.exit(0);