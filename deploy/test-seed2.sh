#!/bin/bash
# Retest the seed with the ORDER fixed: create the seed, keep it in place for the
# whole test, connect a session, then look at the session dir.
set -u
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"
S=root@192.168.100.211

ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no $S "bash -s" <<'REMOTE'
set -u
SEED=/opt/b3d/container-agents/seed2
rm -rf "$SEED"; mkdir -p "$SEED/log/log"
echo "SEEDMARK" > "$SEED/SEEDMARK.txt"
echo "=== host seed ==="
ls -la "$SEED"

echo
echo "=== fresh container on 8152 ==="
docker rm -f b3d-s2 >/dev/null 2>&1
docker run -d --name b3d-s2 -p 8152:8100 \
  -v /opt/b3d/container-agents:/var/lib/b3d \
  -e B3D_AGENT_SEED=/var/lib/b3d/seed2 \
  -e B3D_HOST=192.168.100.211 \
  ghcr.io/kumakaiha/b3d-studio-cloud:latest >/dev/null
for i in $(seq 1 60); do
  c=$(curl -sk -o /dev/null -w '%{http_code}' https://127.0.0.1:8152/healthz 2>/dev/null || echo 000)
  [ "$c" = "200" ] && { echo "  up after ${i}s"; break; }
  sleep 1
done

echo "=== container sees the seed? ==="
docker exec b3d-s2 sh -c 'ls -la /var/lib/b3d/seed2 2>&1 | head -4'

echo
echo "=== open one session ==="
python3 - <<'PY'
import socket, ssl, time
ctx = ssl.create_default_context(); ctx.check_hostname=False; ctx.verify_mode=ssl.CERT_NONE
try:
    s = ctx.wrap_socket(socket.create_connection(("127.0.0.1",8152), timeout=10), server_hostname="h")
    s.send(b"GET /cloud HTTP/1.1\r\nHost: h\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\nSec-WebSocket-Version: 13\r\n\r\n")
    print("  handshake:", "101" if b"101" in s.recv(4096) else "no")
    time.sleep(5); s.close()
except Exception as e:
    print("  err:", str(e)[:80])
PY
sleep 2

echo
echo "=== new session dirs and their markers ==="
docker exec b3d-s2 sh -c 'for d in /var/lib/b3d/agents/s*; do
  [ -d "$d" ] || continue
  m=$(cat "$d/SEEDMARK.txt" 2>/dev/null || echo "none")
  echo "  $(basename $d) marker=$m"
done'

echo
echo "=== agentd log lines about seeding ==="
docker logs b3d-s2 2>&1 | grep -i seed | tail -4 || echo "  no seed lines"
docker exec b3d-s2 sh -c 'tail -6 /opt/b3d/log/agentd.log 2>/dev/null' || true

docker rm -f b3d-s2 >/dev/null 2>&1
rm -rf "$SEED"
echo
echo "production: $(curl -sk -o /dev/null -w '%{http_code}' https://127.0.0.1:8140/healthz)"
REMOTE
