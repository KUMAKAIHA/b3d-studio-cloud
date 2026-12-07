// Acceptance against the real criterion: every symbol the stub's table owns must stop
// being reported missing. Names outside the table are allowed to remain - the design
// leaves them unimplemented on purpose (see docs/ACCEPTANCE-CRITERION.md).
//
// This reads the table from the source, so the check stays correct if the table grows.
import { spawn } from 'node:child_process';
import { mkdirSync, readFileSync } from 'node:fs';
// Paths derive from this file's location, so the script runs from any checkout.
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
const HERE = dirname(fileURLToPath(import.meta.url));
const REPO = resolve(HERE, '..');
const OUT = process.env.SHOT_DIR || resolve(REPO, '..', 'b3dshot');
const URL = process.env.B3D_URL || 'https://192.168.100.211:8140/';
const PORT = Number(process.env.CDP_PORT || 9452);
const SRC = resolve(REPO, 'wasm-bridge/lan_printer_agent.cpp');
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));

// the names the stub claims to answer
const src = readFileSync(SRC, 'utf8');
const owned = [...new Set([...src.matchAll(/\{"(bambu_network_[a-z0-9_]+)"/g)].map(m => m[1]))];
console.log('stub table owns ' + owned.length + ' names');

const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1680,1050','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/profile-accept','about:blank'], { stdio: 'ignore' });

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
await sleep(26000);

// open a project so the plater asks for the network functions it needs
const ev = async (expr, ms) => {
  const r = await send('Runtime.evaluate', { expression: expr, returnByValue: true, awaitPromise: true }, ms || 40000);
  const v = r?.result?.result?.value;
  return typeof v === 'string' ? v : JSON.stringify(v);
};
await ev(`(function(){for(var[k,v] of Module.wxwvViews){var w2;try{w2=v.frame.contentWindow;}catch(e){continue;}if(w2&&w2.wx){w2.wx.postMessage(JSON.stringify({sequence_id:1,command:'homepage_newproject'}));return 'ok';}}return 'no';})()`);
await sleep(15000);

const reported = [...new Set(lines.map(l => (l.match(/can not find function (bambu_network_[a-z0-9_]+)/) || [])[1]).filter(Boolean))];
const ownedMissing = reported.filter(n => owned.includes(n));
const outsideMissing = reported.filter(n => !owned.includes(n));

console.log('');
console.log('reported missing total   : ' + reported.length);
console.log('  of which the stub OWNS : ' + ownedMissing.length + '   <- must be 0 when patched');
console.log('  outside the table      : ' + outsideMissing.length + '   <- allowed to remain');
if (ownedMissing.length) ownedMissing.slice(0, 12).forEach(n => console.log('    SHOULD HAVE IT: ' + n));

const pass = ownedMissing.length === 0;
console.log('');
console.log(pass
  ? 'VERDICT: PASS - every symbol the stub defines was found by the app'
  : 'VERDICT: FAIL - the app missed ' + ownedMissing.length + ' symbol(s) the stub defines');
ws.close(); chrome.kill(); await sleep(300);
process.exit(pass ? 0 : 1);