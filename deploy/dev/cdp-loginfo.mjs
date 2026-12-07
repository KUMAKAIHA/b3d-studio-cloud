// The compatibility line is info-level and filtered out by default. The port exposes
// ?log=info, which writes the level where the program reads it before start-up.
// Check that it works and that m_networking_compatible becomes visible.
import { spawn } from 'node:child_process';
import { mkdirSync } from 'node:fs';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const PORT = 9454;
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1400,900','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/profile-log','about:blank'], { stdio: 'ignore' });
let dev = null;
for (let i = 0; i < 80; i++) { await sleep(500);
  try { const j = await (await fetch('http://127.0.0.1:' + PORT + '/json/version')).json();
        if (j.webSocketDebuggerUrl) { dev = j; break; } } catch {} }
if (!dev) { console.log('no chrome'); chrome.kill(); process.exit(1); }
const tab = await (await fetch('http://127.0.0.1:' + PORT + '/json/new?about:blank', { method: 'PUT' })).json();
const ws = new WebSocket(tab.webSocketDebuggerUrl);
await new Promise(r => ws.onopen = r);
let id = 0; const pend = new Map(); const lines = [];
ws.onmessage = e => { const m = JSON.parse(e.data);
  if (m.id && pend.has(m.id)) { const f = pend.get(m.id); pend.delete(m.id); f(m); return; }
  if (m.method === 'Runtime.consoleAPICalled') {
    lines.push({ t: m.params.type, s: (m.params.args || []).map(a => a.value ?? a.description ?? '').join(' ') });
  } };
const send = (m, p = {}, ms = 30000) => new Promise(res => { const i = ++id;
  const to = setTimeout(() => { pend.delete(i); res(null); }, ms);
  pend.set(i, r => { clearTimeout(to); res(r); });
  try { ws.send(JSON.stringify({ id: i, method: m, params: p })); } catch { clearTimeout(to); res(null); } });
await send('Runtime.enable'); await send('Page.enable');
console.log('goto with ?log=info');
send('Page.navigate', { url: 'https://192.168.100.211:8140/?log=info' });
await sleep(26000);

const compat = lines.filter(l => /m_networking_compatible/.test(l.s));
const startCount = lines.length;
console.log('  console lines total: ' + startCount);
console.log('  info-level present:  ' + lines.filter(l => l.t === 'log' || l.t === 'info').length);
console.log('  compatibility lines: ' + compat.length);
compat.slice(0, 3).forEach(l => console.log('    ' + l.s.slice(0, 100)));

// also check that the level file was honoured
const missing = lines.filter(l => /can not find function bambu_network_/.test(l.s));
console.log('  missing-symbol lines: ' + new Set(missing.map(l => (l.s.match(/bambu_network_[a-z_]+/) || ['?'])[0])).size);
ws.close(); chrome.kill(); await sleep(300); process.exit(0);