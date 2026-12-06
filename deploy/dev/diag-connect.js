// Why does server_connected stay 0 after the readiness poll?
// Ask the plugin directly and print each step's result.
const net = require('net');
const TAB = String.fromCharCode(9);
const NL = String.fromCharCode(10);
function call(cmd, ms) {
  return new Promise(resolve => {
    let buf = '', done = false;
    const finish = v => { if (!done) { done = true; try { s.destroy(); } catch {} resolve(v); } };
    const s = net.createConnection('/run/b3d/agentd.sock');
    s.on('connect', () => s.write('1' + TAB + cmd + TAB + NL));
    s.on('data', c => {
      buf += c.toString();
      let i;
      while ((i = buf.indexOf(NL)) >= 0) {
        const line = buf.slice(0, i); buf = buf.slice(i + 1);
        const p = line.split(TAB);
        if (p[0] === '-') continue;
        if (p[0] === '1') { finish(p[1] === 'ok' ? p.slice(2).join(TAB) : 'ERR:' + (p[2] || '')); return; }
      }
    });
    s.on('error', () => finish('socket-error'));
    s.on('close', () => finish(''));
    setTimeout(() => finish('timeout'), ms || 12000);
  });
}
(async () => {
  console.log('  version           -> ' + JSON.stringify(await call('version')));
  console.log('  server_connected  -> ' + JSON.stringify(await call('server_connected')));
  console.log('  connect_server    -> ' + JSON.stringify(await call('connect_server', 20000)));
  console.log('  server_connected  -> ' + JSON.stringify(await call('server_connected')));
  console.log('  host              -> ' + JSON.stringify(await call('host')));
})();
