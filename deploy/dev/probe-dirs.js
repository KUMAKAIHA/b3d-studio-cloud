// logout is a no-op when signed out, so it cannot demonstrate isolation by effect.
// Instead prove it structurally: each connection gets its own child PID and its own
// config directory. Ask agentd to report the file layout it created per session.
const net = require('net');
const TAB = String.fromCharCode(9);
const NL = String.fromCharCode(10);
const fs = require('fs');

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
  const agents = '/var/lib/b3d/agents';
  const before = fs.readdirSync(agents).filter(d => !d.includes('.')).sort();
  console.log('  session dirs before:', JSON.stringify(before));

  const a = net.createConnection('/run/b3d/agentd.sock');
  await new Promise(r => a.on('connect', r));
  await new Promise(r => setTimeout(r, 2500));
  await callOn(a, 'version');

  const mid = fs.readdirSync(agents).filter(d => !d.includes('.')).sort();
  console.log('  session dirs with one open:', JSON.stringify(mid));

  // a second concurrent session must take a DIFFERENT dir
  const b = net.createConnection('/run/b3d/agentd.sock');
  await new Promise(r => b.on('connect', r));
  await new Promise(r => setTimeout(r, 2500));
  await callOn(b, 'version');

  const two = fs.readdirSync(agents).filter(d => !d.includes('.')).sort();
  console.log('  session dirs with two open:', JSON.stringify(two));
  console.log('  distinct dirs for 2 sessions:', two.length >= 2);

  a.destroy(); b.destroy();
  await new Promise(r => setTimeout(r, 2500));
  const after = fs.readdirSync(agents).filter(d => !d.includes('.')).sort();
  console.log('  session dirs after close:', JSON.stringify(after));
  process.exit(0);
})();