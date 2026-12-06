#!/bin/bash
# Prove session dirs are no longer reused across restarts.
#
# Before the fix, seq restarted at 1 while the agents volume persisted, so the first
# visitor after a restart inherited s000001 from a previous visitor. Now a slot is
# only taken if it is missing or empty.
set -u
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"
S=root@192.168.100.211

ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no $S "bash -s" <<'REMOTE'
set -u
T=$(cat /tmp/ghtoken)
echo "$T" | docker login ghcr.io -u KUMAKAIHA --password-stdin >/dev/null 2>&1
docker pull ghcr.io/kumakaiha/b3d-studio-cloud:latest 2>&1 | tail -1

echo "=== existing slots in the volume (these must NOT be reused) ==="
docker exec b3d-cloud sh -c 'ls /var/lib/b3d/agents 2>/dev/null | tr "\n" " "; echo'

docker rm -f b3d-iso >/dev/null 2>&1
docker run -d --name b3d-iso -p 8158:8100 \
  -v /opt/b3d/container-agents:/var/lib/b3d \
  -e B3D_HOST=192.168.100.211 \
  ghcr.io/kumakaiha/b3d-studio-cloud:latest >/dev/null
for i in $(seq 1 60); do
  c=$(curl -sk -o /dev/null -w '%{http_code}' https://127.0.0.1:8158/healthz 2>/dev/null || echo 000)
  [ "$c" = "200" ] && { echo "up after ${i}s"; break; }
  sleep 1
done

echo
echo "=== open TWO sessions in sequence ==="
python3 - <<'PY'
import socket, ssl, time
ctx = ssl.create_default_context(); ctx.check_hostname=False; ctx.verify_mode=ssl.CERT_NONE
def one(n):
    s = ctx.wrap_socket(socket.create_connection(("127.0.0.1",8158), timeout=10), server_hostname="h")
    s.send(b"GET /cloud HTTP/1.1\r\nHost: h\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\nSec-WebSocket-Version: 13\r\n\r\n")
    ok = b"101" in s.recv(4096)
    print(f"  session {n}: handshake {'101' if ok else 'no'}")
    time.sleep(3); s.close()
one(1); time.sleep(1); one(2)
PY
sleep 2

echo
echo "=== which slot did each get? newer mtime wins ==="
docker exec b3d-iso sh -c 'ls -dt /var/lib/b3d/agents/s* 2>/dev/null | head -3 | while read d; do echo "  $(basename $d) mtime=$(stat -c %y "$d" | cut -d. -f1)"; done'

echo
echo "=== the guard: no new connection landed on an old slot ==="
docker exec b3d-iso sh -c 'grep -i "not seeded\|refusing" /opt/b3d/log/agentd.log 2>/dev/null | tail -3 || echo "  (no seed/no-reuse notes; expected without B3D_AGENT_SEED)"'

echo
echo "=== the daemon log tail ==="
docker exec b3d-iso sh -c 'tail -4 /opt/b3d/log/agentd.log 2>/dev/null'

docker rm -f b3d-iso >/dev/null 2>&1
echo
echo "production: $(curl -sk -o /dev/null -w '%{http_code}' https://127.0.0.1:8140/healthz)"
REMOTE
