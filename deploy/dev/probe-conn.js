const net = require('net');
const TAB = String.fromCharCode(9);
const NL = String.fromCharCode(10);

function call(cmd, payload, ms) {
  return new Promise(resolve => {
    let buf = ''; let done = false;
    const finish = v => { if (!done) { done = true; try { s.destroy(); } catch {} resolve(v); } };
    const s = net.createConnection('/run/b3d/agentd.sock');
    s.on('connect', () => s.write('1' + TAB + cmd + TAB + (payload || '') + NL));
    s.on('data', c => { buf += c.toString(); let i;
      while ((i = buf.indexOf(NL)) >= 0) {
        const line = buf.slice(0, i); buf = buf.slice(i + 1);
        const p = line.split(TAB); if (p[0] !== '1') continue;
        if (p[1] === 'ok') { finish('OK:' + p.slice(2).join(TAB)); return; }
        if (p[1] === 'err') { finish('ERR:' + p.slice(2).join(TAB)); return; }
      } });
    s.on('error', e => finish('socket-error:' + e.message));
    s.on('close', () => finish(''));
    setTimeout(() => finish('TIMEOUT'), ms || 15000);
  });
}

(async () => {
  console.log('  server_connected -> ' + JSON.stringify(await call('server_connected')));
  console.log('  host             -> ' + JSON.stringify(await call('host')));
  console.log('  connect_server   -> ' + JSON.stringify(await call('connect_server', '', 25000)));
  console.log('  server_connected -> ' + JSON.stringify(await call('server_connected')));
})();