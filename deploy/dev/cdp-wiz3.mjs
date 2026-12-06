// Click precisely: the survey showed an <a class=NormalBtn> labelled 开始 in frame 9.
// Use querySelector on that class rather than matching text anywhere.
import { spawn } from 'node:child_process';
import { mkdirSync, writeFileSync } from 'node:fs';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const PORT = 9404;
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1680,1050','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/profile-wiz3','about:blank'], { stdio: 'ignore' });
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

const clickClass = sel => `(function(){
  if (typeof Module === 'undefined' || !Module.wxwvViews) return 'no views';
  for (var [k, v] of Module.wxwvViews) {
    var r = v.frame.getBoundingClientRect();
    if (v.frame.style.display === 'none' || r.width < 300) continue;
    var d; try { d = v.frame.contentDocument; } catch(e){ continue; }
    if (!d) continue;
    var el = d.querySelector(${JSON.stringify(sel)});
    if (el) { el.click(); return JSON.stringify({frame:k, cls:${JSON.stringify(sel)}, text:(el.textContent||'').trim().slice(0,20)}); }
  }
  return JSON.stringify({none:${JSON.stringify(sel)}});
})()`;

async function click(sel, label) {
  const r = await send('Runtime.evaluate', { expression: clickClass(sel), returnByValue: true }, 20000);
  console.log('  ' + label + ' ->', r?.result?.result?.value ?? 'null');
  await sleep(3000);
}

await click('a.NormalBtn', 'start (a.NormalBtn)');
const sv = await send('Runtime.evaluate', { expression: `(function(){
  var out=[];
  for (var [k,v] of Module.wxwvViews) {
    var r=v.frame.getBoundingClientRect();
    if (v.frame.style.display==='none'||r.width<300) continue;
    var d; try{d=v.frame.contentDocument;}catch(e){continue;}
    if(!d||!d.body) continue;
    out.push({frame:k, w:Math.round(r.width), t:d.body.innerText.replace(/\\s+/g,' ').slice(0,140)});
  }
  return JSON.stringify(out);
})()`, returnByValue: true }, 20000);
console.log('=== AFTER START ===');
console.log(sv?.result?.result?.value || 'null');
const shot = await send('Page.captureScreenshot', { format: 'png' }, 25000);
if (shot?.result?.data) { writeFileSync(OUT + '/wiz-step2.png', Buffer.from(shot.result.data, 'base64')); console.log('shot wiz-step2.png'); }
ws.close(); chrome.kill(); await sleep(300); process.exit(0);