// Walk the first-run wizard and see whether the slice workspace appears.
// The wizard lives inside a wxWebView frame; clicking its buttons is the same path a
// user takes, so it exercises the real UI rather than an internal API.
import { spawn } from 'node:child_process';
import { mkdirSync, writeFileSync } from 'node:fs';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const PORT = 9400;
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1680,1050','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/profile-wiz','about:blank'], { stdio: 'ignore' });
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

// click a button by its visible text, inside whichever frame holds it
function clicker(texts) {
  return `(function(){
    var want = ${JSON.stringify(texts)};
    var hits = [];
    if (typeof Module === 'undefined' || !Module.wxwvViews) return JSON.stringify({err:'no views'});
    for (var [k, v] of Module.wxwvViews) {
      var d; try { d = v.frame.contentDocument; } catch (e) { continue; }
      if (!d || !d.body) continue;
      if (v.frame.style.display === 'none') continue;
      var els = d.querySelectorAll('button, a, div, span');
      for (var i = 0; i < els.length; i++) {
        var el = els[i];
        var t = (el.textContent || '').trim();
        if (!t || t.length > 30) continue;
        for (var w = 0; w < want.length; w++) {
          if (t === want[w] || t.indexOf(want[w]) >= 0) {
            var r = el.getBoundingClientRect();
            if (r.width < 5 || r.height < 5) continue;
            el.click();
            hits.push({frame: k, text: t.slice(0,20), x: Math.round(r.x), y: Math.round(r.y)});
            return JSON.stringify({clicked: hits[0]});
          }
        }
      }
    }
    return JSON.stringify({clicked: null, tried: want});
  })()`;
}

const steps = [['开始'], ['中国大陆','中国','大陆'], ['同意','接受','下一步'], ['Bambu Lab','创建','下一步'], ['下一步','完成']];
for (let s = 0; s < steps.length; s++) {
  const expr = clicker(steps[s]);
  const r = await send('Runtime.evaluate', { expression: expr, returnByValue: true }, 20000);
  console.log('  step ' + (s+1) + ' (' + steps[s][0] + ') ->', r?.result?.result?.value ?? 'null');
  await sleep(3500);
}

await sleep(4000);
const state = await send('Runtime.evaluate', { expression: `(function(){
  var out = {frames:0, texts:[]};
  if (typeof Module === 'undefined' || !Module.wxwvViews) return JSON.stringify(out);
  out.frames = Module.wxwvViews.size;
  for (var [k, v] of Module.wxwvViews) {
    if (v.frame.style.display === 'none') continue;
    var r = v.frame.getBoundingClientRect(); if (r.width < 300) continue;
    try { out.texts.push({w: Math.round(r.width), t: v.frame.contentDocument.body.innerText.replace(/\\s+/g,' ').slice(0,120)}); } catch(e){}
  }
  return JSON.stringify(out);
})()`, returnByValue: true }, 20000);
console.log('=== VISIBLE FRAMES AFTER WIZARD ===');
console.log(state?.result?.result?.value || 'null');
const shot = await send('Page.captureScreenshot', { format: 'png' }, 25000);
if (shot?.result?.data) { writeFileSync(OUT + '/after-wizard.png', Buffer.from(shot.result.data, 'base64')); console.log('shot after-wizard.png'); }
ws.close(); chrome.kill(); await sleep(300); process.exit(0);