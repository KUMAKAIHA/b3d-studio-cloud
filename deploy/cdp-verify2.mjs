// CDP verification with per-call timeouts. The page's main thread is busy
// fetching 432 MB, so Runtime.evaluate can block for a long time; every call
// needs a deadline or the whole script hangs.
import { spawn } from 'node:child_process';
import { writeFileSync, mkdirSync, appendFileSync } from 'node:fs';

const TARGET = process.env.TARGET || 'https://192.168.100.211:8100/';
const OUT = process.env.OUT || 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const CHROME = process.env.CHROME || 'C:/Program Files/Google/Chrome/Application/chrome.exe';
const PORT = 9335;
mkdirSync(OUT, { recursive: true });
const LOG = OUT + '/verify.log';
const log = s => { console.log(s); appendFileSync(LOG, s + '\n'); };
try { writeFileSync(LOG, ''); } catch {}

const chrome = spawn(CHROME, [
  '--headless=new', '--no-sandbox', '--disable-gpu-sandbox', '--ignore-certificate-errors',
  '--enable-unsafe-swiftshader', '--use-angle=swiftshader',
  '--window-size=1600,1000',
  '--remote-debugging-port=' + PORT,
  '--user-data-dir=' + OUT + '/profile3',
  'about:blank',
], { stdio: 'ignore' });

const sleep = ms => new Promise(r => setTimeout(r, ms));

let info = null;
for (let i = 0; i < 80; i++) {
  await sleep(500);
  try {
    const j = await (await fetch('http://127.0.0.1:' + PORT + '/json/version')).json();
    if (j.webSocketDebuggerUrl) { info = j; break; }
  } catch {}
}
if (!info) { log('FAIL no devtools'); chrome.kill(); process.exit(1); }
log('chrome ' + info.Browser);

const tab = await (await fetch('http://127.0.0.1:' + PORT + '/json/new?about:blank', { method: 'PUT' })).json();
const ws = new WebSocket(tab.webSocketDebuggerUrl);
await new Promise(r => ws.onopen = r);

let id = 0;
const pending = new Map();
const events = [];
ws.onmessage = e => {
  const m = JSON.parse(e.data);
  if (m.id && pending.has(m.id)) { const f = pending.get(m.id); pending.delete(m.id); f(m); return; }
  if (m.method === 'Runtime.exceptionThrown')
    events.push('[exception] ' + JSON.stringify(m.params.exceptionDetails?.exception?.description || m.params.exceptionDetails?.text || '').slice(0, 300));
  if (m.method === 'Runtime.consoleAPICalled' && m.params.type === 'error')
    events.push('[console] ' + (m.params.args || []).map(a => a.value ?? a.description ?? '').join(' ').slice(0, 250));
};

const send = (method, params = {}, ms = 15000) => new Promise(res => {
  const i = ++id;
  const t = setTimeout(() => { pending.delete(i); res({ __timeout: true }); }, ms);
  pending.set(i, m => { clearTimeout(t); res(m); });
  try { ws.send(JSON.stringify({ id: i, method, params })); } catch { clearTimeout(t); res({ __err: true }); }
});

await send('Runtime.enable');
await send('Page.enable');
log('goto ' + TARGET);
send('Page.navigate', { url: TARGET }, 30000);

const evalJs = async (expr, ms = 10000) => {
  const r = await send('Runtime.evaluate', { expression: expr, returnByValue: true }, ms);
  if (r.__timeout || r.__err) return null;
  return r.result?.result?.value ?? null;
};

let ready = false, last = '', stuck = 0;
for (let i = 0; i < 200; i++) {
  await sleep(2000);
  const v = await evalJs("(function(){var c=document.querySelectorAll('canvas');var s=document.getElementById('progress-text');return JSON.stringify({n:c.length,vis:c.length?getComputedStyle(c[0]).display:'-',st:(s?s.textContent:''),t:document.title})})()", 8000);
  if (v === null) { stuck++; if (stuck % 5 === 0) log('t=' + i * 2 + 's <busy> (' + stuck + ')'); continue; }
  stuck = 0;
  if (v !== last) { log('t=' + i * 2 + 's ' + v); last = v; }
  try {
    const j = JSON.parse(v);
    if (j.n > 0 && j.vis !== 'none' && !/Downloading|Preparing/i.test(j.st)) {
      ready = true; log('CANVAS VISIBLE at ' + i * 2 + 's'); break;
    }
  } catch {}
}

await sleep(10000);
const fin = await evalJs("(function(){var c=document.querySelector('canvas');return JSON.stringify({n:document.querySelectorAll('canvas').length,t:document.title,w:c?c.width:0,h:c?c.height:0})})()", 10000);
log('FINAL ' + (fin || '<busy>'));

const shot = await send('Page.captureScreenshot', { format: 'png' }, 30000);
if (shot?.result?.data) {
  writeFileSync(OUT + '/slicer-211.png', Buffer.from(shot.result.data, 'base64'));
  log('SCREENSHOT ' + OUT + '/slicer-211.png');
} else log('SCREENSHOT failed');

log('READY=' + (ready ? 'yes' : 'no'));
log('EVENTS(' + events.length + ')');
events.slice(0, 8).forEach(e => log('  ' + e));
ws.close(); chrome.kill(); await sleep(300); process.exit(0);
