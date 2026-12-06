import { spawn } from 'node:child_process';
import { writeFileSync, mkdirSync } from 'node:fs';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const PORT = 9374;
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1680,1050','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/profile27','about:blank'], { stdio: 'ignore' });
let dev = null;
for (let i = 0; i < 80; i++) { await sleep(500);
  try { const j = await (await fetch('http://127.0.0.1:' + PORT + '/json/version')).json();
        if (j.webSocketDebuggerUrl) { dev = j; break; } } catch {} }
if (!dev) { chrome.kill(); process.exit(1); }
const tab = await (await fetch('http://127.0.0.1:' + PORT + '/json/new?about:blank', { method: 'PUT' })).json();
const ws = new WebSocket(tab.webSocketDebuggerUrl);
await new Promise(r => ws.onopen = r);
let id = 0; const pend = new Map();
ws.onmessage = e => { const m = JSON.parse(e.data); if (m.id && pend.has(m.id)) { const f = pend.get(m.id); pend.delete(m.id); f(m); } };
const send = (m, p = {}, ms = 30000) => new Promise(res => { const i = ++id;
  const t = setTimeout(() => { pend.delete(i); res(null); }, ms);
  pend.set(i, r => { clearTimeout(t); res(r); });
  try { ws.send(JSON.stringify({ id: i, method: m, params: p })); } catch { clearTimeout(t); res(null); } });
await send('Runtime.enable'); await send('Page.enable');
console.log('goto');
send('Page.navigate', { url: 'https://192.168.100.211:8140/' });
await sleep(21000);

const HELPER = [
  'window.__wizFind = function(label) {',
  '  var fs = Array.from(document.querySelectorAll("iframe[data-wxwv]"));',
  '  for (var i = 0; i < fs.length; i++) {',
  '    var f = fs[i];',
  '    if (f.style.display === "none") continue;',
  '    var d = null; try { d = f.contentDocument; } catch (e) { continue; }',
  '    if (!d || !d.body) continue;',
  '    var txt = d.body.innerText || "";',
  '    if (txt.indexOf("欢迎使用") < 0 && txt.indexOf("登录区域") < 0) continue;',
  '    if (label === null) return {id: f.dataset.wxwv, text: txt.slice(0,200)};',
  '    var all = Array.from(d.querySelectorAll("*")).filter(function(e){',
  '      return e.children.length===0 && (e.textContent||"").trim()===label; });',
  '    if (!all.length) return {err:"label not in wizard", text: txt.slice(0,200)};',
  '    var r = f.getBoundingClientRect(); var b = all[0].getBoundingClientRect();',
  '    return {x: Math.round(r.x+b.x+b.width/2), y: Math.round(r.y+b.y+b.height/2)};',
  '  }',
  '  return {err:"no wizard iframe"};',
  '};'
].join('\n');
await send('Runtime.evaluate', { expression: HELPER, returnByValue: true }, 15000);

async function find(label) {
  const ex = 'JSON.stringify(window.__wizFind(' + (label === null ? 'null' : JSON.stringify(label)) + '))';
  const v = (await send('Runtime.evaluate', { expression: ex, returnByValue: true }, 15000))?.result?.result?.value;
  return JSON.parse(v || '{}');
}
async function clickAt(p) {
  for (const type of ['mouseMoved','mousePressed','mouseReleased']) {
    await send('Input.dispatchMouseEvent', { type, x: p.x, y: p.y, button: 'left', clickCount: 1 }, 10000);
    await sleep(150);
  }
  await sleep(2600);
}
async function shot(n) {
  const s = await send('Page.captureScreenshot', { format: 'png' }, 25000);
  if (s?.result?.data) { writeFileSync(OUT + '/' + n, Buffer.from(s.result.data, 'base64')); console.log('shot ' + n); }
}

console.log('state:', JSON.stringify(await find(null)).slice(0, 200));
const steps = [['开始','s1'], ['中国内地(大陆)','s2'], ['下一步','s3']];
for (const [label, tag] of steps) {
  const pos = await find(label);
  console.log(label + ' -> ' + JSON.stringify(pos).slice(0, 200));
  if (!pos.x) break;
  await clickAt(pos);
  await shot('wiz-' + tag + '.png');
  const st = await find(null);
  console.log('   now: ' + JSON.stringify(st).slice(0, 160));
}
ws.close(); chrome.kill(); await sleep(300); process.exit(0);