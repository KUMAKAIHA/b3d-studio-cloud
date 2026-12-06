import { spawn } from 'node:child_process';
import { writeFileSync, mkdirSync } from 'node:fs';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const PORT = 9376;
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1680,1050','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/profile28','about:blank'], { stdio: 'ignore' });
let dev = null;
for (let i = 0; i < 80; i++) { await sleep(500);
  try { const j = await (await fetch('http://127.0.0.1:' + PORT + '/json/version')).json();
        if (j.webSocketDebuggerUrl) { dev = j; break; } } catch {} }
if (!dev) { chrome.kill(); process.exit(1); }
const tab = await (await fetch('http://127.0.0.1:' + PORT + '/json/new?about:blank', { method: 'PUT' })).json();
const ws = new WebSocket(tab.webSocketDebuggerUrl);
await new Promise(r => ws.onopen = r);
let id = 0; const pend = new Map(); const errs = [];
ws.onmessage = e => { const m = JSON.parse(e.data);
  if (m.id && pend.has(m.id)) { const f = pend.get(m.id); pend.delete(m.id); f(m); return; }
  if (m.method === 'Runtime.consoleAPICalled') {
    const t = (m.params.args || []).map(a => a.value ?? a.description ?? '').join(' ');
    if (/b3d|login|cloud|NetworkAgent|sign/i.test(t)) errs.push(t.slice(0, 150));
  }
};
const send = (m, p = {}, ms = 30000) => new Promise(res => { const i = ++id;
  const t = setTimeout(() => { pend.delete(i); res(null); }, ms);
  pend.set(i, r => { clearTimeout(t); res(r); });
  try { ws.send(JSON.stringify({ id: i, method: m, params: p })); } catch { clearTimeout(t); res(null); } });
await send('Runtime.enable'); await send('Page.enable');
console.log('goto');
send('Page.navigate', { url: 'https://192.168.100.211:8140/' });
await sleep(21000);

const H = [
  'window.__wf = function(label) {',
  '  var fs = Array.from(document.querySelectorAll("iframe[data-wxwv]"));',
  '  for (var i=0;i<fs.length;i++) {',
  '    var f=fs[i]; if (f.style.display==="none") continue;',
  '    var d=null; try { d=f.contentDocument; } catch(e){ continue; }',
  '    if (!d || !d.body) continue;',
  '    var t=d.body.innerText||"";',
  '    if (t.length < 8) continue;',
  '    if (label===null) return {id:f.dataset.wxwv, text:t.slice(0,240)};',
  '    var a=Array.from(d.querySelectorAll("*")).filter(function(e){return e.children.length===0 && (e.textContent||"").trim()===label;});',
  '    if (!a.length) continue;',
  '    var r=f.getBoundingClientRect(), b=a[0].getBoundingClientRect();',
  '    return {x:Math.round(r.x+b.x+b.width/2), y:Math.round(r.y+b.y+b.height/2)};',
  '  }',
  '  return {err:"not found"};',
  '};'
].join('\n');
await send('Runtime.evaluate', { expression: H, returnByValue: true }, 15000);
async function find(l) {
  const ex = 'JSON.stringify(window.__wf(' + (l===null?'null':JSON.stringify(l)) + '))';
  const v = (await send('Runtime.evaluate', { expression: ex, returnByValue: true }, 15000))?.result?.result?.value;
  return JSON.parse(v || '{}');
}
async function click(p) {
  for (const type of ['mouseMoved','mousePressed','mouseReleased']) {
    await send('Input.dispatchMouseEvent', { type, x: p.x, y: p.y, button: 'left', clickCount: 1 }, 10000);
    await sleep(150);
  }
  await sleep(2600);
}
async function shot(n) {
  const s = await send('Page.captureScreenshot', { format: 'png' }, 25000);
  if (s?.result?.data) { writeFileSync(OUT + '/' + n, Buffer.from(s.result.data, 'base64')); console.log('shot ' + n); }
  return s?.result?.data ? 1 : 0;
}

for (const [label, tag] of [['开始','w1'], ['中国内地(大陆)','w2'], ['下一步','w3'], ['同意','w4']]) {
  const pos = await find(label);
  console.log(label + ' -> ' + JSON.stringify(pos).slice(0, 200));
  if (!pos.x) { console.log('  stopping: not found'); break; }
  await click(pos);
  await shot('walk-' + tag + '.png');
  console.log('  now: ' + JSON.stringify(await find(null)).slice(0, 220));
}
console.log('=== CONSOLE (b3d/login/cloud) ===');
errs.slice(-12).forEach(l => console.log('  ' + l));
ws.close(); chrome.kill(); await sleep(300); process.exit(0);