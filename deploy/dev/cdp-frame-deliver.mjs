// Can a main-page script deliver user_ticket_login by running inside a frame?
// wx exists only per-frame, so the message has to originate there.
import { spawn } from 'node:child_process';
import { mkdirSync } from 'node:fs';
const OUT = 'C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dshot';
const PORT = 9394;
mkdirSync(OUT, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));
const chrome = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--no-sandbox','--ignore-certificate-errors','--enable-unsafe-swiftshader',
   '--window-size=1680,1050','--remote-debugging-port=' + PORT,
   '--user-data-dir=' + OUT + '/profile32','about:blank'], { stdio: 'ignore' });
let dev = null;
for (let i = 0; i < 80; i++) { await sleep(500);
  try { const j = await (await fetch('http://127.0.0.1:' + PORT + '/json/version')).json();
        if (j.webSocketDebuggerUrl) { dev = j; break; } } catch {} }
if (!dev) { chrome.kill(); process.exit(1); }
const tab = await (await fetch('http://127.0.0.1:' + PORT + '/json/new?about:blank', { method: 'PUT' })).json();
const ws = new WebSocket(tab.webSocketDebuggerUrl);
await new Promise(r => ws.onopen = r);
let id = 0; const pend = new Map(); const logs = [];
ws.onmessage = e => { const m = JSON.parse(e.data);
  if (m.id && pend.has(m.id)) { const f = pend.get(m.id); pend.delete(m.id); f(m); return; }
  if (m.method === 'Runtime.consoleAPICalled') {
    const t = (m.params.args || []).map(a => a.value ?? a.description ?? '').join(' ');
    if (/b3d|ticket|script|blocked|wx/i.test(t)) logs.push(t.slice(0, 180));
  }
};
const send = (m, p = {}, ms = 30000) => new Promise(res => { const i = ++id;
  const t = setTimeout(() => { pend.delete(i); res(null); }, ms);
  pend.set(i, r => { clearTimeout(t); res(r); });
  try { ws.send(JSON.stringify({ id: i, method: m, params: p })); } catch { clearTimeout(t); res(null); } });
await send('Runtime.enable'); await send('Page.enable');
console.log('goto');
send('Page.navigate', { url: 'https://192.168.100.211:8140/' });
await sleep(20000);

// enumerate frames and what each has
const survey = `(() => {
  if (typeof Module === 'undefined' || !Module.wxwvViews) return JSON.stringify({err:'no Module.wxwvViews'});
  var out = [];
  Module.wxwvViews.forEach(function (v, k) {
    var d = null, txt = '', hasWx = 'n/a';
    try { d = v.frame.contentDocument; txt = (d.body ? d.body.innerText : '').slice(0, 60).replace(/\\s+/g,' '); } catch (e) { txt = 'cross-origin'; }
    try { var w = v.frame.contentWindow; hasWx = typeof (w && w.wx); } catch (e) { hasWx = 'blocked'; }
    out.push({ id: k, disp: v.frame.style.display, w: Math.round(v.frame.getBoundingClientRect().width), hasWx: hasWx, text: txt });
  });
  return JSON.stringify(out);
})()`;
const s = await send('Runtime.evaluate', { expression: survey, returnByValue: true }, 20000);
console.log('=== FRAMES ===');
try { JSON.parse(s?.result?.result?.value || '[]').forEach(f => console.log('  ' + JSON.stringify(f))); }
catch (e) { console.log(s?.result?.result?.value); }

// try delivering through each visible frame that has wx
const deliver = `(async () => {
  if (typeof Module === 'undefined' || !Module.wxwvViews) return JSON.stringify({err:'no Module'});
  var tried = [];
  for (var [k, v] of Module.wxwvViews) {
    if (v.frame.style.display === 'none') continue;
    try {
      var w = v.frame.contentWindow;
      if (!w || typeof w.wx === 'undefined') { tried.push({id:k, skipped:'no wx'}); continue; }
      w.wx.postMessage(JSON.stringify({command:'user_ticket_login', sequence_id:'1', data:{ticket:'probe-'+k}}));
      tried.push({id:k, sent:true});
    } catch (e) { tried.push({id:k, err:String(e).slice(0,60)}); }
  }
  await new Promise(r => setTimeout(r, 3000));
  return JSON.stringify({tried: tried, notice: (document.getElementById('b3d-notice')||{}).textContent||''});
})()`;
const d = await send('Runtime.evaluate', { expression: deliver, returnByValue: true, awaitPromise: true }, 30000);
console.log('=== DELIVER ===');
console.log(d?.result?.result?.value || '?');
console.log('=== CONSOLE ===');
logs.slice(-8).forEach(l => console.log('  ' + l));
ws.close(); chrome.kill(); await sleep(300); process.exit(0);