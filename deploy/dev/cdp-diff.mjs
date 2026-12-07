// Compare what the page requests on the working (8194) and broken (8140) containers.
// Same script, two runs, diff the 404s. Guessing has failed twice.
import { spawn } from 'node:child_process';
import { mkdirSync } from 'node:fs';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));
async function run(port, tag) {
  const PORT = 9470 + (tag === 'bad' ? 1 : 0);
  const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
    ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
     '--window-size=1200,800','--remote-debugging-port=' + PORT,
     '--user-data-dir=' + OUT + '/prof-' + tag,'about:blank'], { stdio: 'ignore' });
  let dev = null;
  for (let i = 0; i < 80; i++) { await sleep(500);
    try { const j = await (await fetch('http://127.0.0.1:' + PORT + '/json/version')).json();
          if (j.webSocketDebuggerUrl) { dev = j; break; } } catch {} }
  if (!dev) { chrome.kill(); return null; }
  const tab = await (await fetch('http://127.0.0.1:' + PORT + '/json/new?about:blank', { method: 'PUT' })).json();
  const ws = new WebSocket(tab.webSocketDebuggerUrl);
  await new Promise(r => ws.onopen = r);
  let id = 0; const pend = new Map(); const bad = [];
  ws.onmessage = e => { const m = JSON.parse(e.data);
    if (m.id && pend.has(m.id)) { const f = pend.get(m.id); pend.delete(m.id); f(m); return; }
    if (m.method === 'Network.responseReceived') {
      const r = m.params.response;
      if (r.status >= 400) bad.push(r.status + ' ' + r.url.replace('https://192.168.100.211:' + port, ''));
    } };
  const send = (mth, p = {}, ms = 40000) => new Promise(res => { const i = ++id;
    const to = setTimeout(() => { pend.delete(i); res(null); }, ms);
    pend.set(i, r => { clearTimeout(to); res(r); });
    try { ws.send(JSON.stringify({ id: i, method: mth, params: p })); } catch { clearTimeout(to); res(null); } });
  await send('Runtime.enable'); await send('Page.enable'); await send('Network.enable');
  send('Page.navigate', { url: 'https://192.168.100.211:' + port + '/' });
  await sleep(30000);
  ws.close(); chrome.kill();
  return [...new Set(bad)];
}
(async () => {
  const good = await run(8194, 'good');
  const bad = await run(8140, 'bad');
  console.log('  WORKING (8194) failed requests: ' + (good ? good.length : 'n/a'));
  (good || []).slice(0, 8).forEach(x => console.log('    ' + x.slice(0, 100)));
  console.log('  BROKEN  (8140) failed requests: ' + (bad ? bad.length : 'n/a'));
  (bad || []).slice(0, 8).forEach(x => console.log('    ' + x.slice(0, 100)));
  process.exit(0);
})();