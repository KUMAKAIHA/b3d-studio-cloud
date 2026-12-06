// Does agentd's ticket_login answer, or hang, on an invalid ticket?
// That is what the new bridge now calls, so its failure mode matters.
const net = require('net');
const TAB = String.fromCharCode(9);
const NL = String.fromCharCode(10);

function call(cmd, payload, ms) {
  return new Promise(resolve => {
    let buf = '';
    let done = false;
    const finish = v => { if (!done) { done = true; try { s.destroy(); } catch {} resolve(v); } };
    const s = net.createConnection('/run/b3d/agentd.sock');
    s.on('connect', () => s.write('1' + TAB + cmd + TAB + (payload || '') + NL));
    s.on('data', c => {
      buf += c.toString();
      let i;
      while ((i = buf.indexOf(NL)) >= 0) {
        const line = buf.slice(0, i); buf = buf.slice(i + 1);
        const p = line.split(TAB);
        if (p[0] !== '1') continue;
        if (p[1] === 'ok') { finish('OK:' + p.slice(2).join(TAB)); return; }
        if (p[1] === 'err') { finish('ERR:' + p.slice(2).join(TAB)); return; }
      }
    });
    s.on('error', e => finish('socket-error:' + e.message));
    s.on('close', () => finish(''));
    setTimeout(() => finish('TIMEOUT'), ms || 15000);
  });
}

(async () => {
  console.log('  is_login   -> ' + JSON.stringify(await call('is_login')));
  console.log('  version    -> ' + JSON.stringify(await call('version')));
  console.log('  ticket_login(invalid) -> ' + JSON.stringify(await call('ticket_login', 'not-a-real-ticket-0000', 50000)));
  console.log('  is_login   -> ' + JSON.stringify(await call('is_login')));
})();