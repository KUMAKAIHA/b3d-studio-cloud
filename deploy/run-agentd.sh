#!/bin/bash
# Bring the cloud side up: agentd (plugin host) + gateway (websocket door),
# then prove the whole chain answers end to end.
set -u
SO=/opt/b3d/plugin/libbambu_networking.so
SOCK=/run/b3d/agentd.sock
CFG=/var/lib/b3d/agents
AGENTD=/opt/b3dgoal/src/agentd/agentd

mkdir -p /run/b3d "$CFG" /opt/b3d/log
chmod 755 /run/b3d
rm -f "$SOCK"

echo "=== agentd ==="
pkill -f "agentd $SOCK" 2>/dev/null
sleep 0.5
[ -f "$SO" ] || { echo "FAIL: plugin missing at $SO"; exit 1; }

B3D_LOGFILE=/opt/b3d/log/agentd.log nice -n -5 "$AGENTD" "$SOCK" "$SO" "$CFG" \
  >/opt/b3d/log/agentd.out 2>&1 &
APID=$!

# dlopen of a 22 MB plugin plus thread setup is not instant; poll, do not sleep-guess.
for i in $(seq 1 100); do
  [ -S "$SOCK" ] && break
  kill -0 $APID 2>/dev/null || break
  sleep 0.1
done
if [ ! -S "$SOCK" ]; then
  echo "FAIL: socket never appeared"
  cat /opt/b3d/log/agentd.out
  exit 1
fi
echo "socket up: $SOCK (pid $APID)"

echo "=== gateway ==="
pkill -f 'b3d/gateway.mjs' 2>/dev/null
sleep 0.5
AGENTD_SOCK="$SOCK" PORT=8200 nohup node /opt/b3d/gateway.mjs >/opt/b3d/log/gateway.log 2>&1 &
for i in $(seq 1 60); do
  curl -sf -o /dev/null http://127.0.0.1:8200/healthz && break
  sleep 0.2
done
curl -s -o /dev/null -w 'gateway.healthz=%{http_code}\n' http://127.0.0.1:8200/healthz

echo "=== end-to-end through the websocket ==="
node - <<'JS'
const ws = new WebSocket('ws://127.0.0.1:8200/');
const got = [];
ws.onopen = () => {
  ['version', 'is_login', 'host', 'server_connected'].forEach((c, i) =>
    ws.send(JSON.stringify({ id: String(i + 1), cmd: c, payload: '' })));
};
ws.onmessage = e => {
  const m = JSON.parse(e.data);
  got.push(m);
  if (got.filter(r => r.type === 'reply').length >= 4) {
    got.forEach(r => console.log('  ' + JSON.stringify(r)));
    console.log('CHAIN-OK');
    ws.close(); process.exit(0);
  }
};
setTimeout(() => { console.log('  TIMEOUT, got ' + got.length); got.forEach(r => console.log('  ' + JSON.stringify(r))); process.exit(1); }, 15000);
JS
