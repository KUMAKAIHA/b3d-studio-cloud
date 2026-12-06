// Read the app's own verdict on plugin compatibility. It logs m_networking_compatible
// and exposes network_plugin_compability to the guide page - either is a direct answer
// from the application, not an outside guess.
import { spawn } from 'node:child_process';
import { mkdirSync } from 'node:fs';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const PORT = 9432;
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1680,1050','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/profile-cmp','about:blank'], { stdio: 'ignore' });
let dev = null;
for (let i = 0; i < 80; i++) { await sleep(500);
  try { const j = await (await fetch('http://127.0.0.1:' + PORT + '/json/version')).json();
        if (j.webSocketDebuggerUrl) { dev = j; break; } } catch {} }
if (!dev) { console.log('no chrome'); chrome.kill(); process.exit(1); }
const tab = await (await fetch('http://127.0.0.1:' + PORT + '/json/new?about:blank', { method: 'PUT' })).json();
const ws = new WebSocket(tab.webSocketDebuggerUrl);
await new Promise(r => ws.onopen = r);
let id = 0; const pend = new Map(); const logs = [];
ws.onmessage = e => { const m = JSON.parse(e.data);
  if (m.id && pend.has(m.id)) { const f = pend.get(m.id); pend.delete(m.id); f(m); return; }
  if (m.method === 'Runtime.consoleAPICalled') {
    const t = (m.params.args || []).map(a => a.value ?? a.description ?? '').join(' ');
    if (/networking_compatible|compability|plugin|network/i.test(t)) logs.push(t.slice(0, 170));
  } };
const send = (m, p = {}, ms = 30000) => new Promise(res => { const i = ++id;
  const to = setTimeout(() => { pend.delete(i); res(null); }, ms);
  pend.set(i, r => { clearTimeout(to); res(r); });
  try { ws.send(JSON.stringify({ id: i, method: m, params: p })); } catch { clearTimeout(to); res(null); } });
await send('Runtime.enable'); await send('Page.enable');
send('Page.navigate', { url: 'https://192.168.100.211:8140/' });
await sleep(22000);

// the guide page receives the profile json; look for it in every frame's globals
const probe = `(function(){
  var out = {frames: [], found: []};
  if (typeof Module === 'undefined' || !Module.wxwvViews) return JSON.stringify({err:'no views'});
  out.frames = Module.wxwvViews.size;
  for (var [k,v] of Module.wxwvViews) {
    var w; try { w = v.frame.contentWindow; } catch(e) { continue; }
    if (!w) continue;
    var names = ['m_ProfileJson','ProfileJson','__profile','profileJson','guideData'];
    for (var i=0;i<names.length;i++){
      try { if (w[names[i]] && JSON.stringify(w[names[i]]).indexOf('network_plugin') >= 0) {
        out.found.push({frame:k, key:names[i], value:JSON.stringify(w[names[i]]).slice(0,300)}); } } catch(e){}
    }
  }
  return JSON.stringify(out);
})()`;
const r = await send('Runtime.evaluate', { expression: probe, returnByValue: true }, 25000);
console.log('=== GUIDE PROFILE PROBE ===');
console.log(r?.result?.result?.value ?? 'null');
console.log('=== CONSOLE (plugin-related) ===');
logs.slice(-8).forEach(l => console.log('  ' + l));
ws.close(); chrome.kill(); await sleep(300); process.exit(0);