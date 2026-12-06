// Drive the system Chrome over CDP (Node 22+ has a global WebSocket, so this
// needs no npm packages). Real browser, real GPU-less WebGL, real 432 MB fetch.
import { spawn } from 'node:child_process';
import { writeFileSync, mkdirSync } from 'node:fs';

const TARGET = process.env.TARGET || 'http://192.168.100.211:8100/';
const OUT = process.env.OUT || 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const CHROME = process.env.CHROME || 'C:/Program Files/Google/Chrome/Application/chrome.exe';
const PORT = 9333;
mkdirSync(OUT, { recursive: true });

const chrome = spawn(CHROME, [
  '--headless=new', '--no-sandbox', '--disable-gpu-sandbox',
  '--enable-unsafe-swiftshader', '--use-angle=swiftshader',
  '--window-size=1600,1000',
  '--remote-debugging-port=' + PORT,
  '--user-data-dir=' + OUT + '/profile',
  'about:blank',
], { stdio: 'ignore' });

const sleep = ms => new Promise(r => setTimeout(r, ms));

// wait for the debugging endpoint
let wsUrl = null;
for (let i = 0; i < 60; i++) {
  await sleep(500);
  try {
    const r = await fetch('http://127.0.0.1:' + PORT + '/json/version');
    const j = await r.json();
    wsUrl = j.webSocketDebuggerUrl;
    if (wsUrl) { console.log('chrome', j.Browser); break; }
  } catch {}
}
if (!wsUrl) { console.log('FAIL: no devtools endpoint'); chrome.kill(); process.exit(1); }

// new tab
const tabR = await fetch('http://127.0.0.1:' + PORT + '/json/new?about:blank', { method: 'PUT' });
const tab = await tabR.json();
const ws = new WebSocket(tab.webSocketDebuggerUrl);
await new Promise(r => ws.onopen = r);

let id = 0;
const pending = new Map();
const events = [];
ws.onmessage = e => {
  const m = JSON.parse(e.data);
  if (m.id && pending.has(m.id)) { pending.get(m.id)(m); pending.delete(m.id); }
  else if (m.method === 'Runtime.consoleAPICalled' && m.params.type === 'error')
    events.push('[console] ' + (m.params.args?.[0]?.value ?? '').toString().slice(0, 200));
  else if (m.method === 'Runtime.exceptionThrown')
    events.push('[exception] ' + (m.params.exceptionDetails?.exception?.description ?? '').slice(0, 300));
  else if (m.method === 'Network.loadingFailed')
    events.push('[netfail] ' + m.params.errorText);
};
const send = (method, params = {}) => new Promise(res => {
  const i = ++id;
  pending.set(i, res);
  ws.send(JSON.stringify({ id: i, method, params }));
});

await send('Runtime.enable');
await send('Network.enable');
await send('Page.enable');

console.log('goto', TARGET);
await send('Page.navigate', { url: TARGET });

const evalJs = async expr => {
  const r = await send('Runtime.evaluate', { expression: expr, returnByValue: true, awaitPromise: false });
  return r.result?.result?.value;
};

let ready = false, last = '';
for (let i = 0; i < 150; i++) {
  await sleep(2000);
  const st = JSON.stringify(await evalJs(`(()=>{const c=document.querySelectorAll('canvas');return{canvases:c.length,vis:c.length?getComputedStyle(c[0]).display:'-',status:(document.getElementById('progress-text')||{}).textContent||'',title:document.title||''}})()`));
  if (st !== last) { console.log('t=' + i * 2 + 's', st); last = st; }
  const j = JSON.parse(st || '{}');
  if (j.canvases > 0 && j.vis !== 'none') { ready = true; console.log('CANVAS VISIBLE at ' + i * 2 + 's'); break; }
}

await sleep(12000);
const fin = await evalJs(`(()=>{const c=document.querySelector('canvas');return{canvases:document.querySelectorAll('canvas').length,title:document.title,w:c?c.width:0,h:c?c.height:0}})()`);
console.log('FINAL', JSON.stringify(fin));

const shot = await send('Page.captureScreenshot', { format: 'png' });
const p = OUT + '/slicer-211.png';
writeFileSync(p, Buffer.from(shot.result.data, 'base64'));
console.log('SCREENSHOT', p);
console.log('READY=' + (ready ? 'yes' : 'no'));
console.log('EVENTS(' + events.length + ')');
events.slice(0, 10).forEach(e => console.log('  ' + e));

ws.close();
chrome.kill();
await sleep(500);
process.exit(0);
