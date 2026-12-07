// Three separate browser processes, loaded one after another (as real users would),
// each doing a full cold load. Measures server memory with three live sessions.
import { spawn } from 'node:child_process';
import { mkdirSync } from 'node:fs';
import { execSync } from 'node:child_process';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));

function serverMem(label) {
  try {
    const out = execSync(
      'ssh -i "C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell" -p 22022 -o StrictHostKeyChecking=no root@192.168.100.211 ' +
      '"docker stats --no-stream --format \\"{{.MemUsage}}\\" b3d-cloud; docker exec b3d-cloud sh -c \\"pgrep -c b3d-agentd\\""',
      { timeout: 90000 }).toString().trim().split(String.fromCharCode(10));
    console.log('  ' + label + ': mem=' + (out[0] || '?') + '  agentd=' + (out[1] || '?'));
  } catch (e) { console.log('  ' + label + ': probe failed'); }
}

async function oneTab(n) {
  const PORT = 9460 + n;
  const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
    ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
     '--window-size=1200,800','--remote-debugging-port=' + PORT,
     '--user-data-dir=' + OUT + '/profile-seq' + n,'about:blank'], { stdio: 'ignore' });
  let dev = null;
  for (let i = 0; i < 80; i++) { await sleep(500);
    try { const j = await (await fetch('http://127.0.0.1:' + PORT + '/json/version')).json();
          if (j.webSocketDebuggerUrl) { dev = j; break; } } catch {} }
  if (!dev) { chrome.kill(); return null; }
  const tab = await (await fetch('http://127.0.0.1:' + PORT + '/json/new?about:blank', { method: 'PUT' })).json();
  const ws = new WebSocket(tab.webSocketDebuggerUrl);
  await new Promise(r => ws.onopen = r);
  let id = 0; const pend = new Map();
  ws.onmessage = e => { const m = JSON.parse(e.data);
    if (m.id && pend.has(m.id)) { const f = pend.get(m.id); pend.delete(m.id); f(m); } };
  const send = (mth, p = {}, ms = 30000) => new Promise(res => { const i = ++id;
    const to = setTimeout(() => { pend.delete(i); res(null); }, ms);
    pend.set(i, r => { clearTimeout(to); res(r); });
    try { ws.send(JSON.stringify({ id: i, method: mth, params: p })); } catch { clearTimeout(to); res(null); } });
  await send('Runtime.enable'); await send('Page.enable');
  send('Page.navigate', { url: 'https://192.168.100.211:8140/' });
  await sleep(26000);
  const r = await send('Runtime.evaluate', { expression: 'document.querySelectorAll("canvas").length', returnByValue: true }, 20000);
  const c = r?.result?.result?.value ?? '?';
  console.log('  tab ' + n + ': canvases=' + c);
  return { ws, chrome };
}

(async () => {
  serverMem('baseline');
  const live = [];
  for (let n = 1; n <= 3; n++) {
    const t = await oneTab(n);
    if (t) live.push(t);
    serverMem('after tab ' + n);
  }
  for (const t of live) { try { t.ws.close(); t.chrome.kill(); } catch (e) {} }
  await sleep(8000);
  serverMem('after closing');
  process.exit(0);
})();