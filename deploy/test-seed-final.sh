#!/bin/bash
# Does B3D_AGENT_SEED work now? Marker file, fresh container, one session.
set -u
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"
S=root@192.168.100.211

ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no $S "bash -s" <<'REMOTE'
set -u
T=$(cat /tmp/ghtoken)
echo "$T" | docker login ghcr.io -u KUMAKAIHA --password-stdin >/dev/null 2>&1
docker pull ghcr.io/kumakaiha/b3d-studio-cloud:latest 2>&1 | tail -1

SEED=/opt/b3d/container-agents/seedfin
rm -rf "$SEED"; mkdir -p "$SEED"
echo "FINALMARK" > "$SEED/FINALMARK.txt"

docker rm -f b3d-fin >/dev/null 2>&1
docker run -d --name b3d-fin -p 8156:8100 \
  -v /opt/b3d/container-agents:/var/lib/b3d \
  -e B3D_AGENT_SEED=/var/lib/b3d/seedfin \
  -e B3D_HOST=192.168.100.211 \
  ghcr.io/kumakaiha/b3d-studio-cloud:latest >/dev/null
for i in $(seq 1 60); do
  c=$(curl -sk -o /dev/null -w '%{http_code}' https://127.0.0.1:8156/healthz 2>/dev/null || echo 000)
  [ "$c" = "200" ] && { echo "up after ${i}s"; break; }
  sleep 1
done

echo "=== note existing session dirs (the trap from last round) ==="
docker exec b3d-fin sh -c 'ls /var/lib/b3d/agents 2>/dev/null | wc -l'

python3 - <<'PY'
import socket, ssl, time
ctx = ssl.create_default_context(); ctx.check_hostname=False; ctx.verify_mode=ssl.CERT_NONE
s = ctx.wrap_socket(socket.create_connection(("127.0.0.1",8156), timeout=10), server_hostname="h")
s.send(b"GET /cloud HTTP/1.1\r\nHost: h\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\nSec-WebSocket-Version: 13\r\n\r\n")
print("handshake:", "101" if b"101" in s.recv(4096) else "no")
time.sleep(5); s.close()
PY
sleep 2

echo
echo "=== daemon log: seeding decisions ==="
docker exec b3d-fin sh -c 'grep -i "seed" /opt/b3d/log/agentd.log 2>/dev/null | tail -4 || echo "  no seed lines"'

echo
echo "=== markers in session dirs ==="
docker exec b3d-fin sh -c 'for d in /var/lib/b3d/agents/s*; do [ -d "$d" ] || continue; echo "  $(basename $d) mark=$(cat $d/FINALMARK.txt 2>/dev/null || echo none)"; done'

docker rm -f b3d-fin >/dev/null 2>&1; rm -rf "$SEED"
echo
echo "production: $(curl -sk -o /dev/null -w '%{http_code}' https://127.0.0.1:8140/healthz)"
REMOTE
