// Ask agentd two plain questions over its unix socket.
// Uses String.fromCharCode to build the tab so no escaping layer can mangle it.
const net = require('net');
const TAB = String.fromCharCode(9);
const NL = String.fromCharCode(10);
function call(cmd) {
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
    setTimeout(() => finish('timeout'), 10000);
  });
}
(async () => {
  for (const c of ['version', 'host', 'is_login']) {
    console.log('  ' + c + ' -> ' + JSON.stringify(await call(c)));
  }
})();
