// Measure memory under real concurrent sessions, not one idle sample.
// Open N websockets to the gateway, let each establish, and read agentd children + RSS.
const net = require('net');
const TAB = String.fromCharCode(9);
const NL = String.fromCharCode(10);
const { execSync } = require('child_process');

function callOn(s, cmd, ms) {
  return new Promise(resolve => {
    let buf = '';
    const onData = c => {
      buf += c.toString();
      let i;
      while ((i = buf.indexOf(NL)) >= 0) {
        const line = buf.slice(0, i); buf = buf.slice(i + 1);
        const p = line.split(TAB);
        if (p[0] !== '1') continue;
        s.removeListener('data', onData);
        resolve(p[1] === 'ok' ? 'ok' : 'err');
        return;
      }
    };
    s.on('data', onData);
    s.write('1' + TAB + cmd + TAB + NL);
    setTimeout(() => { s.removeListener('data', onData); resolve('timeout'); }, ms || 12000);
  });
}

function snapshot(label) {
  let kids = 0, rssTotal = 0;
  try {
    const pids = execSync("pgrep -f 'b3d-agentd' || true").toString().trim().split(String.fromCharCode(10)).filter(Boolean);
    kids = pids.length;
    for (const pid of pids) {
      try {
        const rss = execSync('awk \'/VmRSS/{print $2}\' /proc/' + pid + '/status 2>/dev/null || echo 0').toString().trim();
        rssTotal += parseInt(rss || '0', 10);
      } catch (e) {}
    }
  } catch (e) {}
  console.log('  ' + label + ': processes=' + kids + ' totalRSS=' + Math.round(rssTotal / 1024) + ' MB');
  return { kids, rssTotal };
}

(async () => {
  snapshot('idle');
  const socks = [];
  for (let i = 0; i < 8; i++) {
    const s = net.createConnection('/run/b3d/agentd.sock');
    socks.push(s);
    await new Promise(r => s.on('connect', r));
    await new Promise(r => setTimeout(r, 700));
    await callOn(s, 'version');
  }
  await new Promise(r => setTimeout(r, 4000));
  snapshot('8 concurrent');
  for (const s of socks) { try { s.destroy(); } catch (e) {} }
  await new Promise(r => setTimeout(r, 6000));
  snapshot('after close');
  process.exit(0);
})();