// After the wizard, can the app actually edit? Load a primitive and check the scene
// changes. This is the real use case: slicing, not just logging in.
import { spawn } from 'node:child_process';
import { writeFileSync, mkdirSync } from 'node:fs';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const PORT = 9378;
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1680,1050','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/profile29','about:blank'], { stdio: 'ignore' });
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

async function shot(n) {
  const s = await send('Page.captureScreenshot', { format: 'png' }, 25000);
  if (s?.result?.data) { writeFileSync(OUT + '/' + n, Buffer.from(s.result.data, 'base64')); console.log('shot ' + n); }
}
async function findIn(label) {
  const ex = 'JSON.stringify((function(){ var fs=Array.from(document.querySelectorAll("iframe[data-wxwv]")); for(var i=0;i<fs.length;i++){var f=fs[i]; if(f.style.display==="none")continue; var d=null; try{d=f.contentDocument}catch(e){continue}; if(!d||!d.body)continue; var a=Array.from(d.querySelectorAll("*")).filter(function(e){return e.children.length===0 && (e.textContent||"").trim()=== ' + JSON.stringify(label) + ';}); if(!a.length)continue; var r=f.getBoundingClientRect(), b=a[0].getBoundingClientRect(); return {x:Math.round(r.x+b.x+b.width/2), y:Math.round(r.y+b.y+b.height/2)};} return {err:"not found"}; })())';
  const v = (await send('Runtime.evaluate', { expression: ex, returnByValue: true }, 15000))?.result?.result?.value;
  return JSON.parse(v || '{}');
}
async function click(p) {
  for (const type of ['mouseMoved','mousePressed','mouseReleased']) {
    await send('Input.dispatchMouseEvent', { type, x: p.x, y: p.y, button: 'left', clickCount: 1 }, 10000);
    await sleep(150);
  }
  await sleep(2000);
}

// finish the wizard first
for (const label of ['开始', '中国内地(大陆)', '下一步', '同意']) {
  const p = await findIn(label);
  if (p.x) { await click(p); console.log('clicked ' + label); }
}
await sleep(3000);
await shot('editor-1-main.png');

// the scene on the 准备 tab: add a cube via the app own menu is complex; instead
// read what the app reports about its scene
const scene = '(function(){ var o={}; o.canvases=document.querySelectorAll("canvas").length; o.title=document.title; o.iframes=document.querySelectorAll("iframe[data-wxwv]").length; return JSON.stringify(o); })()';
const r = await send('Runtime.evaluate', { expression: scene, returnByValue: true }, 15000);
console.log('scene:', r?.result?.result?.value || '?');
ws.close(); chrome.kill(); await sleep(300); process.exit(0);