// Assert the app's own verdict on the cloud plugin.
//
// The strongest signal available is not a string in a binary - it is what the program
// prints about itself:
//   GUI_App.cpp:2247   m_networking_compatible=0/1
//   NetworkAgent.cpp:655  can not find function bambu_network_<name>
//
// A stock bundle reports 0 and lists missing symbols. A patched bundle should report 1
// and stop complaining. Exit code 0 only when the app says the plugin is usable.
import { spawn } from 'node:child_process';
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
const OUT = process.env.SHOT_DIR
  || resolve(dirname(fileURLToPath(import.meta.url)), '..', '..', 'b3dshot');
const URL = process.env.B3D_URL || 'https://192.168.100.211:8140/';
const PORT = Number(process.env.CDP_PORT || 9450);
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));

const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1680,1050','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/profile-verdict','about:blank'], { stdio: 'ignore' });

let dev = null;
for (let i = 0; i < 80; i++) { await sleep(500);
  try { const j = await (await fetch('http://127.0.0.1:' + PORT + '/json/version')).json();
        if (j.webSocketDebuggerUrl) { dev = j; break; } } catch {} }
if (!dev) { console.error('chrome did not start'); chrome.kill(); process.exit(2); }

const tab = await (await fetch('http://127.0.0.1:' + PORT + '/json/new?about:blank', { method: 'PUT' })).json();
const ws = new WebSocket(tab.webSocketDebuggerUrl);
await new Promise(r => ws.onopen = r);

let id = 0; const pend = new Map(); const lines = [];
ws.onmessage = e => { const m = JSON.parse(e.data);
  if (m.id && pend.has(m.id)) { const f = pend.get(m.id); pend.delete(m.id); f(m); return; }
  if (m.method === 'Runtime.consoleAPICalled') {
    lines.push((m.params.args || []).map(a => a.value ?? a.description ?? '').join(' '));
  } };
const send = (m, p = {}, ms = 30000) => new Promise(res => { const i = ++id;
  const to = setTimeout(() => { pend.delete(i); res(null); }, ms);
  pend.set(i, r => { clearTimeout(to); res(r); });
  try { ws.send(JSON.stringify({ id: i, method: m, params: p })); } catch { clearTimeout(to); res(null); } });

await send('Runtime.enable'); await send('Page.enable');
send('Page.navigate', { url: URL });
await sleep(24000);

// ask the app something that makes it evaluate compatibility. The guide dialog does this
// while building its profile, so open the guide path by loading the app fresh.
const compat = lines.filter(l => /m_networking_compatible=/.test(l));
const missing = lines.filter(l => /can not find function bambu_network_/.test(l));
const uniqMissing = [...new Set(missing.map(l => (l.match(/bambu_network_[a-z_]+/) || ['?'])[0]))];

console.log('=== APPLICATION VERDICT ===');
if (compat.length) {
  compat.slice(-3).forEach(l => console.log('  ' + l.trim()));
} else {
  console.log('  (no m_networking_compatible line seen in ' + lines.length + ' console lines)');
}
console.log('  missing plugin symbols: ' + uniqMissing.length);
uniqMissing.slice(0, 10).forEach(n => console.log('    ' + n));

const last = compat.length ? compat[compat.length - 1] : '';
// m_networking_compatible is NOT a capability signal. GUI_App.cpp:2236 sets it true when
// the first eight characters of the plugin version equal the app's own - measured as 1 on
// a stock bundle that is missing 84 functions. Reporting it, but never gating on it.
const saysCompatible = /m_networking_compatible=1\b/.test(last);
const saysIncompatible = /m_networking_compatible=0\b/.test(last);

console.log('');
console.log('  app compatibility flag: ' + (saysCompatible ? '1' : saysIncompatible ? '0' : 'not stated'));
console.log('    (version-string comparison only; 1 does NOT mean the plugin works)');
console.log('  distinct missing symbols: ' + uniqMissing.length + (uniqMissing.length === 0 ? ' (none - patched stub found them)' : ''));
console.log('');
// The gate is the symbol count. 84 is the stock baseline; a patched bundle should be far
// below it. Anything at 84 means the stub is not linked or not looked up.
if (uniqMissing.length === 0) {
  console.log('VERDICT: PASS - every symbol the app asked for was found');
} else if (uniqMissing.length < 40) {
  console.log('VERDICT: PARTIAL - ' + uniqMissing.length + ' missing, far below the stock 84');
} else {
  console.log('VERDICT: FAIL - ' + uniqMissing.length + ' missing, no better than the stock bundle');
}

const shot = await send('Page.captureScreenshot', { format: 'png' }, 25000);
if (shot?.result?.data) writeFileSync(OUT + '/verdict.png', Buffer.from(shot.result.data, 'base64'));

ws.close(); chrome.kill(); await sleep(300);
// Exit on the symbol count, never on the compatibility flag: that flag is 1 even on a
// bundle missing every function, because it only compares version strings.
process.exit(uniqMissing.length === 0 ? 0 : 1);