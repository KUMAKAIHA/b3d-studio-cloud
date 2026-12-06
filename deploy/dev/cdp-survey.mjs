// Click the wizard buttons precisely: the previous attempt matched a text container
// instead of the button, so nothing advanced. Restrict to clickable elements and
// require the text to be exact or very short.
import { spawn } from 'node:child_process';
import { mkdirSync, writeFileSync } from 'node:fs';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const PORT = 9402;
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1680,1050','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/profile-wiz2','about:blank'], { stdio: 'ignore' });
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

// list every clickable element in the wizard frame, so the next click is informed
const survey = `(function(){
  if (typeof Module === 'undefined' || !Module.wxwvViews) return 'no views';
  var out = [];
  for (var [k, v] of Module.wxwvViews) {
    var r = v.frame.getBoundingClientRect();
    if (v.frame.style.display === 'none' || r.width < 300) continue;
    var d; try { d = v.frame.contentDocument; } catch(e){ continue; }
    if (!d || !d.body) continue;
    var seen = [];
    d.querySelectorAll('button, input[type=button], a, [onclick], .btn, [role=button]').forEach(function(el){
      var t = (el.textContent || el.value || '').trim().replace(/\\s+/g,' ');
      var rr = el.getBoundingClientRect();
      if (rr.width < 5 || rr.height < 5) return;
      seen.push({tag: el.tagName, cls: (el.className||'').toString().slice(0,24), t: t.slice(0,24), x: Math.round(rr.x), y: Math.round(rr.y), w: Math.round(rr.width), h: Math.round(rr.height)});
    });
    if (seen.length) out.push({frame: k, w: Math.round(r.width), clickables: seen});
  }
  return JSON.stringify(out);
})()`;
const sv = await send('Runtime.evaluate', { expression: survey, returnByValue: true }, 20000);
console.log('=== CLICKABLE ELEMENTS ===');
console.log(sv?.result?.result?.value || 'null');
ws.close(); chrome.kill(); await sleep(300); process.exit(0);