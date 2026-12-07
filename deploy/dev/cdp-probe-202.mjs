const CDP = 'http://127.0.0.1:9222';
const sleep = ms => new Promise(r => setTimeout(r, ms));
(async () => {
  const list = await (await fetch(CDP + '/json/list')).json();
  console.log('pages: ' + list.length);
  list.forEach(p => console.log('  type=' + p.type + ' ws=' + (p.webSocketDebuggerUrl || 'none').slice(0, 70)));
  const page = list.find(p => p.webSocketDebuggerUrl);
  if (!page) { console.log('  none'); process.exit(1); }
  console.log('connecting to: ' + page.webSocketDebuggerUrl.slice(0, 80));
  const ws = new WebSocket(page.webSocketDebuggerUrl);
  const opened = await Promise.race([
    new Promise(r => { ws.onopen = () => r('open'); }),
    sleep(8000).then(() => 'timeout'),
  ]);
  console.log('  socket: ' + opened);
  if (opened !== 'open') { process.exit(2); }
  ws.send(JSON.stringify({ id: 1, method: 'Browser.getVersion' }));
  const got = await Promise.race([
    new Promise(r => { ws.onmessage = e => r(String(e.data).slice(0, 140)); }),
    sleep(8000).then(() => 'timeout'),
  ]);
  console.log('  reply: ' + got);
  ws.close(); process.exit(0);
})();