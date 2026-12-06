// Isolation only matters if the plugin actually writes its state into the per-session
// directory. Open one session, make it do work that touches config, and see whether
// that session's dir gains content while a second session's dir stays empty.
const net = require('net');
const fs = require('fs');
const TAB = String.fromCharCode(9);
const NL = String.fromCharCode(10);
const AGENTS = '/var/lib/b3d/agents';

function snapshot() {
  const out = {};
  for (const d of fs.readdirSync(AGENTS)) {
    if (d.includes('.')) continue;
    try {
      const n = fs.readdirSync(AGENTS + '/' + d).length;
      if (n > 0) out[d] = n;
    } catch (e) {}
  }
  return out;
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
    setTimeout(() => { s.removeListener('data', onData); resolve('TIMEOUT'); }, ms || 15000);
  });
}

(async () => {
  const before = snapshot();
  console.log('  dirs with content before:', Object.keys(before).length);

  const a = net.createConnection('/run/b3d/agentd.sock');
  await new Promise(r => a.on('connect', r));
  await new Promise(r => setTimeout(r, 3000));
  await callOn(a, 'version');
  // a call that makes the plugin initialise its config
  await callOn(a, 'connect_server', '', 12000);
  await new Promise(r => setTimeout(r, 3000));

  const after = snapshot();
  const newOnes = Object.keys(after).filter(k => !(k in before));
  console.log('  dirs that gained content:', JSON.stringify(newOnes));
  console.log('  contents of the new dir:',
    newOnes.length ? JSON.stringify(fs.readdirSync(AGENTS + '/' + newOnes[0])) : 'none');

  a.destroy();
  process.exit(0);
})();