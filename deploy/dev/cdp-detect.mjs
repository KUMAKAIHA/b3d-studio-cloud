// Verify a slice happened without a human looking at the screenshot.
// The tabs are canvas-drawn, so compare a strip of pixels: the active tab is filled
// green, the inactive ones are dark. When slicing completes the app switches to 预览.
// That change is a measurable difference in the same region.
import { spawn } from 'node:child_process';
import { mkdirSync, writeFileSync } from 'node:fs';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const PORT = 9444;
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1680,1050','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/profile-detect','about:blank'], { stdio: 'ignore' });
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
const ev = async (expr, ms) => {
  const r = await send('Runtime.evaluate', { expression: expr, returnByValue: true, awaitPromise: true }, ms || 40000);
  return r?.result?.result?.value ?? 'null';
};
const clickAt = async (x, y) => {
  await send('Input.dispatchMouseEvent', { type: 'mouseMoved', x, y }, 8000); await sleep(120);
  await send('Input.dispatchMouseEvent', { type: 'mousePressed', x, y, button: 'left', clickCount: 1 }, 8000); await sleep(90);
  await send('Input.dispatchMouseEvent', { type: 'mouseReleased', x, y, button: 'left', clickCount: 1 }, 8000);
};
const sendCmd = (obj) => ev(`(function(){var m=${JSON.stringify('M')};for(var[k,v] of Module.wxwvViews){var w2;try{w2=v.frame.contentWindow;}catch(e){continue;}if(w2&&w2.wx&&w2.wx.postMessage){w2.wx.postMessage(m);return JSON.stringify({sent:true});}}return JSON.stringify({sent:false});})()`.replace('"M"', JSON.stringify(JSON.stringify(obj))));

await send('Runtime.enable'); await send('Page.enable');
send('Page.navigate', { url: 'https://192.168.100.211:8140/' });
await sleep(20000);

const clickSel = (sel) => ev(`(function(){for(var[k,v] of Module.wxwvViews){var r=v.frame.getBoundingClientRect();if(v.frame.style.display==='none'||r.width<300)continue;var d;try{d=v.frame.contentDocument;}catch(e){continue;}if(!d)continue;var el=d.querySelector(${JSON.stringify('S')});if(!el)continue;el.click();return 'ok';}return 'none';})()`.replace('"S"', JSON.stringify(sel)));
for (const [lbl, sel, w] of [['welcome','a.NormalBtn',4000],['region','div.RegionItem:nth-of-type(2)',4000],['next','div.NormalBtn',4000],['agree','div.NormalBtn',4000],['printer','div.NormalBtn',4000],['finish','div.NormalBtn:last-of-type',6000]]) {
  await clickSel(sel); await sleep(w);
}

await ev(`(async function(){var r=await fetch('/testmodel/cube20.stl');var b=new Uint8Array(await r.arrayBuffer());try{FS.mkdirTree('/home/web_user/Uploads');}catch(e){}FS.writeFile('/home/web_user/Uploads/cube20.stl',b);return 'w';})()`, 60000);
await sendCmd({sequence_id:1, command:'homepage_newproject'}); await sleep(13000);
await sendCmd({sequence_id:2, command:'homepage_open_recentfile', data:{path:'/home/web_user/Uploads/cube20.stl'}}); await sleep(14000);

// sample the tab strip before slicing: 准备 should be the active (green) one
const sample = async (label) => {
  const shot = await send('Page.captureScreenshot', { format: 'png' }, 25000);
  if (!shot?.result?.data) return label + ': no shot';
  const buf = Buffer.from(shot.result.data, 'base64');
  const path = OUT + '/tab-' + label + '.png';
  writeFileSync(path, buf);
  // decode just enough: use sharp-free PNG size heuristic via canvas in the page instead
  const px = await ev(`(async function(){
    var img = new Image();
    img.src = 'data:image/png;base64,${'B64'}';
    await img.decode();
    var c = document.createElement('canvas'); c.width = img.width; c.height = img.height;
    var g = c.getContext('2d'); g.drawImage(img, 0, 0);
    // 准备 tab is around x=130..230, 预览 around x=280..380, y=45
    function at(x, y) { var d = g.getImageData(x, y, 1, 1).data; return d[0] + ',' + d[1] + ',' + d[2]; }
    return JSON.stringify({zunbei: at(180, 45), yulan: at(330, 45)});
  })()`.replace(`${'"B64"'}`, JSON.stringify(buf.toString('base64'))), 25000);
  return label + ': ' + px;
};

console.log('  before slice -> ' + await sample('before'));
await clickAt(1450, 47);
await sleep(13000);
console.log('  after slice  -> ' + await sample('after'));
ws.close(); chrome.kill(); await sleep(300); process.exit(0);