// Do two concurrent sessions get independent config directories and state?
// This is the multi-account isolation claim; measure it rather than assume it.
const net = require('net');
const TAB = String.fromCharCode(9);
const NL = String.fromCharCode(10);

function open() {
  return net.createConnection('/run/b3d/agentd.sock');
}

function callOn(s, cmd, payload, ms) {
  return new Promise(resolve => {
    let buf = '';
    const onData = c => {
      buf += c.toString();
      let i;
      while ((i = buf.indexOf(NL)) >= 0) {
        const line = buf.slice(0, i); buf = buf.slice(i + 1);
        const p = line.split(TAB);
        if (p[0] !== '1') continue;
        if (p[1] === 'ok') { s.removeListener('data', onData); resolve('OK:' + p.slice(2).join(TAB)); return; }
        if (p[1] === 'err') { s.removeListener('data', onData); resolve('ERR:' + p.slice(2).join(TAB)); return; }
      }
    };
    s.on('data', onData);
    s.write('1' + TAB + cmd + TAB + (payload || '') + NL);
    setTimeout(() => { s.removeListener('data', onData); resolve('TIMEOUT'); }, ms || 12000);
  });
}

(async () => {
  const a = open(); const b = open();
  await new Promise(r => a.on('connect', r));
  await new Promise(r => b.on('connect', r));
  await new Promise(r => setTimeout(r, 3000));
  const va = await callOn(a, 'version');
  const vb = await callOn(b, 'version');
  const la = await callOn(a, 'is_login');
  const lb = await callOn(b, 'is_login');
  console.log('  session A version ->', va);
  console.log('  session B version ->', vb);
  console.log('  A is_login ->', la, '  B is_login ->', lb);
  // a command that changes per-session state, then read both
  const ca = await callOn(a, 'connect_server', '', 20000);
  console.log('  A connect_server ->', ca);
  const la2 = await callOn(a, 'is_login');
  const lb2 = await callOn(b, 'is_login');
  console.log('  after A connect: A is_login ->', la2, ' B is_login ->', lb2);
  a.destroy(); b.destroy();
  process.exit(0);
})();