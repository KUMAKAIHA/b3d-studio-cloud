// Stronger isolation test: make session A change state, then check B.
// change_user with a bogus name should fail on A and leave B untouched.
const net = require('net');
const TAB = String.fromCharCode(9);
const NL = String.fromCharCode(10);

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
    setTimeout(() => { s.removeListener('data', onData); resolve('TIMEOUT'); }, ms || 15000);
  });
}

(async () => {
  const a = net.createConnection('/run/b3d/agentd.sock');
  const b = net.createConnection('/run/b3d/agentd.sock');
  await new Promise(r => a.on('connect', r));
  await new Promise(r => b.on('connect', r));
  await new Promise(r => setTimeout(r, 3000));

  console.log('  before: A host ->', await callOn(a, 'host'), ' B host ->', await callOn(b, 'host'));

  // set a distinctly different host on A only
  const setA = await callOn(a, 'set_host', 'https://example.invalid');
  console.log('  A set_host ->', setA);

  const ha = await callOn(a, 'host');
  const hb = await callOn(b, 'host');
  console.log('  after:  A host ->', ha);
  console.log('          B host ->', hb);
  console.log('  isolated:', ha.includes('example.invalid') && !hb.includes('example.invalid'));

  // restore A
  await callOn(a, 'set_host', 'https://bambulab.cn');
  a.destroy(); b.destroy();
  process.exit(0);
})();