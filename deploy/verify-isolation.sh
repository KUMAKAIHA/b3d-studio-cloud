#!/bin/bash
# Prove the multi-account claim, not just state it.
#
# Two concurrent websocket sessions against the live gateway. Each must get:
#   - its own gateway session id
#   - its own agentd child (different PID)
#   - its own config directory
# and neither may see the other's user.
set -u
GW=127.0.0.1:8200
SOCK=/run/b3d/agentd.sock

echo "=== baseline ==="
echo "agentd parent: $(pgrep -f 'agentd /run/b3d' | head -1)"
before=$(pgrep -fc "agentd" || echo 0)
echo "agentd processes before: $before"

echo
echo "=== open two sessions at the same time ==="
node - <<'JS' &
const net = require('net');
function sess(name) {
  return new Promise(res => {
    const s = net.createConnection(8200, '127.0.0.1');
    let hs = false, buf = Buffer.alloc(0), got = [];
    const key = require('crypto').randomBytes(16).toString('base64');
    s.on('connect', () => {
      s.write('GET / HTTP/1.1\r\nHost: 127.0.0.1:8200\r\nUpgrade: websocket\r\n' +
              'Connection: Upgrade\r\nSec-WebSocket-Key: ' + key +
              '\r\nSec-WebSocket-Version: 13\r\n\r\n');
    });
    s.on('data', c => {
      buf = Buffer.concat([buf, c]);
      if (!hs) {
        const i = buf.indexOf('\r\n\r\n');
        if (i < 0) return;
        hs = true; buf = buf.subarray(i + 4);
        // ask who am I
        const body = Buffer.from(JSON.stringify({ id: '1', cmd: 'is_login', payload: '' }));
        const mask = require('crypto').randomBytes(4);
        const head = Buffer.from([0x81, 0x80 | body.length]);
        const m = Buffer.alloc(body.length);
        for (let k = 0; k < body.length; k++) m[k] = body[k] ^ mask[k & 3];
        s.write(Buffer.concat([head, mask, m]));
        return;
      }
      // parse one frame
      if (buf.length < 2) return;
      const len = buf[1] & 0x7f;
      if (buf.length < 2 + len) return;
      const txt = buf.subarray(2, 2 + len).toString();
      try { got.push(JSON.parse(txt)); } catch (e) {}
      if (got.some(g => g.type === 'reply')) {
        got.forEach(g => console.log(name + ' | ' + JSON.stringify(g)));
        s.destroy(); res();
      }
    });
    setTimeout(() => { s.destroy(); res(); }, 15000);
  });
}
(async () => {
  await Promise.all([sess('A'), sess('B')]);
  process.exit(0);
})();
JS
WAIT=$!
sleep 2
echo "agentd processes during: $(pgrep -fc agentd || echo 0)"
pgrep -af 'agentd' | grep -v 'b3d-agentd /run' | sed 's/^/  /' | head -6
wait $WAIT 2>/dev/null

echo
echo "=== per-session config dirs ==="
ls -d /var/lib/b3d/agents/s* 2>/dev/null | tail -6

echo
echo "=== memory: parent + idle children ==="
ps -o pid,rss,cmd -C agentd 2>/dev/null | head -8 || \
  ps aux | grep -E '[a]gentd' | awk '{printf "  %s rss=%dKB %s\n", $2, $6, $11}' | head -8
