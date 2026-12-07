// Connect to the chrome on 202 over CDP and render the app.
// Reports canvases: a healthy BambuStudio shows ~36; a dead start-up shows 2.
const URL_ = process.argv[2];
const OUT = process.argv[3] || '/opt/b3d/shots';
import { writeFileSync } from 'node:fs';
const CDP = 'http://127.0.0.1:9222';
const sleep = ms => new Promise(r => setTimeout(r, ms));
(async () => {
  const v = await (await fetch(CDP + '/json/version')).json();
  console.log('  ' + (v.Browser || 'chrome'));
  // browserless does not answer PUT /json/new the way chrome does; use the page it
  // already has. If the list is empty, fall back to asking for one.
  let list = await (await fetch(CDP + '/json/list')).json();
  if (!Array.isArray(list) || list.length === 0) {
    try { list = [await (await fetch(CDP + '/json/new', { method: 'PUT' })).json()]; } catch (e) { list = []; }
  }
  const page = (list || []).find(t => t.webSocketDebuggerUrl && t.type !== 'browser') || (list || [])[0];
  if (!page || !page.webSocketDebuggerUrl) { console.log('  no debuggable page'); process.exit(2); }
  const tab = page;
  const ws = new WebSocket(tab.webSocketDebuggerUrl);
  await new Promise(r => ws.onopen = r);
  let id = 0; const pend = new Map(); const exc = [];
  ws.onmessage = e => { const m = JSON.parse(e.data);
    if (m.id && pend.has(m.id)) { const f = pend.get(m.id); pend.delete(m.id); f(m); return; }
    if (m.method === 'Runtime.exceptionThrown') {
      const d = m.params.exceptionDetails;
      exc.push(((d.exception && d.exception.description) || d.text || '').split(String.fromCharCode(10))[0]);
    } };
  const send = (m, p = {}, ms = 60000) => new Promise(res => { const i = ++id;
    const to = setTimeout(() => { pend.delete(i); res(null); }, ms);
    pend.set(i, r => { clearTimeout(to); res(r); });
    try { ws.send(JSON.stringify({ id: i, method: m, params: p })); } catch { clearTimeout(to); res(null); } });
  await send('Runtime.enable'); await send('Page.enable');
  send('Page.navigate', { url: URL_ });
  await sleep(40000);
  const r = await send('Runtime.evaluate', { expression: 'document.querySelectorAll("canvas").length', returnByValue: true }, 30000);
  const n = r?.result?.result?.value;
  const shot = await send('Page.captureScreenshot', { format: 'png' }, 40000);
  if (shot?.result?.data) {
    const p = OUT + '/render-202.png';
    writeFileSync(p, Buffer.from(shot.result.data, 'base64'));
    console.log('  screenshot: ' + p);
  }
  console.log('  canvases: ' + n);
  console.log('  exceptions: ' + exc.length);
  exc.slice(0, 3).forEach(x => console.log('    ! ' + x.slice(0, 120)));
  ws.close();
  process.exit(n >= 20 ? 0 : 1);
})();