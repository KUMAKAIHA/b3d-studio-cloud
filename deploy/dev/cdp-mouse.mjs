// The UI is drawn on canvas, so querySelector cannot reach its controls. A real mouse
// event at the button's screen coordinates is the same path a person takes.
import { spawn } from 'node:child_process';
import { mkdirSync, writeFileSync } from 'node:fs';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const PORT = 9428;
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1680,1050','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/profile-mouse','about:blank'], { stdio: 'ignore' });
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

async function ev(expr, ms) {
  const r = await send('Runtime.evaluate', { expression: expr, returnByValue: true, awaitPromise: true }, ms || 30000);
  return r?.result?.result?.value ?? 'null';
}

// real mouse click at page coordinates
async function mouseClick(x, y) {
  await send('Input.dispatchMouseEvent', { type: 'mousePressed', x, y, button: 'left', clickCount: 1 }, 8000);
  await sleep(60);
  await send('Input.dispatchMouseEvent', { type: 'mouseReleased', x, y, button: 'left', clickCount: 1 }, 8000);
}

// wizard via selectors
const clickSel = (sel) => `(function(){for(var[k,v] of Module.wxwvViews){var r=v.frame.getBoundingClientRect();if(v.frame.style.display==='none'||r.width<300)continue;var d;try{d=v.frame.contentDocument;}catch(e){continue;}if(!d)continue;var el=d.querySelector(${JSON.stringify('S')});if(!el)continue;el.click();return 'ok';}return 'none';})()`.replace('"S"', JSON.stringify(sel));
async function w(sel, wait) { await ev(clickSel(sel)); await sleep(wait || 4000); }
await w('a.NormalBtn');
await w('div.RegionItem:nth-of-type(2)');
await w('div.NormalBtn');
await w('div.NormalBtn');
await w('div.NormalBtn');
await w('div.NormalBtn:last-of-type', 6000);
await ev(`(function(){for(var[k,v] of Module.wxwvViews){var r=v.frame.getBoundingClientRect();if(v.frame.style.display==='none'||r.width<300)continue;var d;try{d=v.frame.contentDocument;}catch(e){continue;}var el=d&&d.querySelector('div.Menu_Btn.Btn_Green');if(el){el.click();return 'ok';}}return 'no';})()`);
await sleep(16000);

// where is the 切片单盘 button? The screenshot puts it near x=1470, y=47 in a 1680-wide
// window. The canvas is device-pixel scaled, so use the CSS coordinates of the page.
console.log('=== viewport ===');
console.log(await ev(`JSON.stringify({w: innerWidth, h: innerHeight, dpr: devicePixelRatio})`));

// sweep a few candidate points and report any state change
const before = await ev(`(function(){var c=document.querySelector('canvas');return c?c.width+'x'+c.height:'none';})()`);
console.log('  main canvas:', before);

// the button sits at the far right of the top bar; try its centre
const pts = [[1470, 47], [1510, 47], [1420, 47]];
for (const [x, y] of pts) {
  await mouseClick(x, y);
  await sleep(2500);
  const state = await ev(`(function(){
    var t = document.body.innerText.replace(/\\s+/g,' ');
    return JSON.stringify({hasSlicing: t.indexOf('切片中')>=0, hasPreview: t.indexOf('预览')>=0, snippet: t.slice(0,80)});
  })()`);
  console.log('  click ' + x + ',' + y + ' -> ' + state);
}

await sleep(3000);
const shot = await send('Page.captureScreenshot', { format: 'png' }, 25000);
if (shot?.result?.data) { writeFileSync(OUT + '/after-slice-click.png', Buffer.from(shot.result.data, 'base64')); console.log('shot after-slice-click.png'); }
ws.close(); chrome.kill(); await sleep(300); process.exit(0);