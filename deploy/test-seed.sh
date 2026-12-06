#!/bin/bash
# Test B3D_AGENT_SEED end to end with a synthetic seed directory.
#
# This cannot prove a real BambuStudio session works (that needs a real account), but
# it does prove the mechanism: the seed is copied into the new session dir before the
# agent starts, and the boot log says so.
set -u
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"
S=root@192.168.100.211

ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no $S "bash -s" <<'REMOTE'
set -u
echo "=== build a synthetic seed with a marker file ==="
SEED=/opt/b3d/container-agents/seedtest
rm -rf "$SEED"; mkdir -p "$SEED/log/log"
printf 'SEED-MARKER-%s\n' "$(date +%s)" > "$SEED/SEED-MARKER.txt"
printf 'placeholder' > "$SEED/BambuNetworkEngine.conf"
ls -la "$SEED" | head -5

echo
echo "=== restart the container pointing at it ==="
docker rm -f b3d-seedtest >/dev/null 2>&1
docker run -d --name b3d-seedtest -p 8148:8100 \
  -v /opt/b3d/container-agents:/var/lib/b3d \
  -v /opt/b3d/tls:/etc/nginx/b3d-tls \
  -e B3D_HOST=192.168.100.211 \
  -e B3D_AGENT_SEED=/var/lib/b3d/seedtest \
  ghcr.io/kumakaiha/b3d-studio-cloud:latest >/dev/null

for i in $(seq 1 90); do
  c=$(curl -sk -o /dev/null -w '%{http_code}' https://127.0.0.1:8148/healthz 2>/dev/null || echo 000)
  [ "$c" = "200" ] && { echo "  up after ${i}s"; break; }
  sleep 1
done

echo
echo "=== open a session so a child forks ==="
python3 - <<'PY'
import socket, ssl, time
ctx = ssl.create_default_context(); ctx.check_hostname=False; ctx.verify_mode=ssl.CERT_NONE
try:
    s = ctx.wrap_socket(socket.create_connection(("127.0.0.1",8148), timeout=10), server_hostname="127.0.0.1")
    s.send(b"GET /cloud HTTP/1.1\r\nHost: h\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\nSec-WebSocket-Version: 13\r\n\r\n")
    print("  handshake:", "101" if b"101" in s.recv(4096) else "no")
    time.sleep(4); s.close()
except Exception as e:
    print("  err:", str(e)[:60])
PY
sleep 2

echo
echo "=== did the session get the seed? ==="
docker exec b3d-seedtest sh -c 'for d in /var/lib/b3d/agents/s*; do
  [ -d "$d" ] || continue
  m=$(cat "$d/SEED-MARKER.txt" 2>/dev/null || echo "none")
  echo "  $(basename $d)  marker=$m"
done' | tail -6

echo
echo "=== the boot log said so? ==="
docker logs b3d-seedtest 2>&1 | grep -i 'seeded' | tail -3 || echo "  (no seeded line)"

echo
echo "=== clean up ==="
docker rm -f b3d-seedtest >/dev/null 2>&1 && echo "  removed"
rm -rf "$SEED"

echo "=== production untouched ==="
curl -sk -o /dev/null -w "  8140 healthz=%{http_code}\n" https://127.0.0.1:8140/healthz
REMOTE
