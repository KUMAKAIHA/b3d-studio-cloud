// Walk the wizard to the end, one step at a time with a wait after each click.
// Then report what the workspace looks like and whether a slice entry point exists.
import { spawn } from 'node:child_process';
import { mkdirSync, writeFileSync } from 'node:fs';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const PORT = 9410;
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1680,1050','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/profile-wiz6','about:blank'], { stdio: 'ignore' });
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

// generic clicker: find the wizard frame by any of the given markers, click the first
// element whose trimmed text equals one of the wanted labels.
const clickIn = (markers, labels) => `(function(){
  var M = ${JSON.stringify(markers)}, L = ${JSON.stringify(labels)};
  for (var [k,v] of Module.wxwvViews) {
    var r=v.frame.getBoundingClientRect();
    if (v.frame.style.display==='none'||r.width<300) continue;
    var d; try{d=v.frame.contentDocument;}catch(e){continue;}
    if(!d||!d.body) continue;
    var txt=d.body.innerText;
    var hit=false; for (var mi=0;mi<M.length;mi++){ if(txt.indexOf(M[mi])>=0){hit=true;break;} }
    if(!hit) continue;
    // Prefer a real button element first. A bare text match inside a wrapper div
    // reports x:0 and clicks the container, which does nothing - measured: clicking
    // the wrapper left the wizard on the welcome screen.
    var preferred = d.querySelectorAll('a.NormalBtn, div.NormalBtn, button, a');
    var pools = [preferred, [...d.querySelectorAll('div, span')]];
    for (var pi = 0; pi < pools.length; pi++) {
      var els = [...pools[pi]];
      for (var i=0;i<els.length;i++){
        var el=els[i], t=(el.textContent||'').trim();
        if(t.length>20) continue;
        for (var li=0;li<L.length;li++){
          if (t===L[li]) {
            var rr=el.getBoundingClientRect();
            if(rr.width<20||rr.height<12) continue;
            // A container that merely contains the label has almost the same box as
            // its child; require the element itself to be small enough to be the control.
            if(rr.width>420) continue;
            el.click(); return JSON.stringify({frame:k, pool:pi, clicked:t, x:Math.round(rr.x), y:Math.round(rr.y), w:Math.round(rr.width)});
          }
        }
      }
    }
    return JSON.stringify({frame:k, noLabel:L, text:txt.replace(/\\s+/g,' ').slice(0,100)});
  }
  return JSON.stringify({noFrame:M});
})()`;

async function step(name, markers, labels, wait) {
  const r = await ev(clickIn(markers, labels));
  console.log('  ' + name + ' -> ' + r);
  await sleep(wait || 4000);
}

await step('welcome', ['开始'], ['开始']);
await step('region', ['请选择登录区域'], ['中国内地(大陆)']);
await step('next', ['请选择登录区域'], ['下一步']);
await step('agree', ['使用条款','隐私政策'], ['同意']);

// what comes after the terms
const s1 = await ev(`(function(){var out=[];for(var[k,v] of Module.wxwvViews){var r=v.frame.getBoundingClientRect();if(v.frame.style.display==='none'||r.width<300)continue;var d;try{d=v.frame.contentDocument;}catch(e){continue;}if(!d||!d.body)continue;out.push({w:Math.round(r.width),t:d.body.innerText.replace(/\\s+/g,' ').slice(0,170)});}return JSON.stringify(out);})()`);
console.log('=== AFTER AGREE ===');
console.log(s1);

// keep clicking 下一步 / 完成 until the wizard frame disappears
for (let i = 0; i < 4; i++) {
  const r = await ev(clickIn(['下一步','完成','选择打印机','Bambu Lab'], ['下一步','完成','跳过']));
  console.log('  auto ' + (i+1) + ' -> ' + r);
  if (r.indexOf('noFrame') >= 0) break;
  await sleep(4000);
}

const s2 = await ev(`(function(){var out=[];for(var[k,v] of Module.wxwvViews){var r=v.frame.getBoundingClientRect();if(v.frame.style.display==='none'||r.width<300)continue;var d;try{d=v.frame.contentDocument;}catch(e){continue;}if(!d||!d.body)continue;out.push({w:Math.round(r.width),t:d.body.innerText.replace(/\\s+/g,' ').slice(0,170)});}return JSON.stringify(out);})()`);
console.log('=== FINAL ===');
console.log(s2);
const shot = await send('Page.captureScreenshot', { format: 'png' }, 25000);
if (shot?.result?.data) { writeFileSync(OUT + '/workspace.png', Buffer.from(shot.result.data, 'base64')); console.log('shot workspace.png'); }
ws.close(); chrome.kill(); await sleep(300); process.exit(0);