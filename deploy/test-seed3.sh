#!/bin/bash
# Final seed test, watching the ACTUAL log file the daemon writes.
set -u
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"
S=root@192.168.100.211

ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no $S "bash -s" <<'REMOTE'
set -u
SEED=/opt/b3d/container-agents/seed3
rm -rf "$SEED"; mkdir -p "$SEED"
echo "MARK3" > "$SEED/MARK3.txt"

docker rm -f b3d-s3 >/dev/null 2>&1
docker run -d --name b3d-s3 -p 8154:8100 \
  -v /opt/b3d/container-agents:/var/lib/b3d \
  -e B3D_AGENT_SEED=/var/lib/b3d/seed3 \
  -e B3D_HOST=192.168.100.211 \
  ghcr.io/kumakaiha/b3d-studio-cloud:latest >/dev/null
for i in $(seq 1 60); do
  c=$(curl -sk -o /dev/null -w '%{http_code}' https://127.0.0.1:8154/healthz 2>/dev/null || echo 000)
  [ "$c" = "200" ] && { echo "up after ${i}s"; break; }
  sleep 1
done

python3 - <<'PY'
import socket, ssl, time
ctx = ssl.create_default_context(); ctx.check_hostname=False; ctx.verify_mode=ssl.CERT_NONE
s = ctx.wrap_socket(socket.create_connection(("127.0.0.1",8154), timeout=10), server_hostname="h")
s.send(b"GET /cloud HTTP/1.1\r\nHost: h\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\nSec-WebSocket-Version: 13\r\n\r\n")
print("handshake:", "101" if b"101" in s.recv(4096) else "no")
time.sleep(5); s.close()
PY
sleep 2

echo
echo "=== the daemon log, looking for seeding ==="
docker exec b3d-s3 sh -c 'grep -i "seed" /opt/b3d/log/agentd.log 2>/dev/null | tail -5 || echo "  no seed lines in log"'

echo
echo "=== session markers ==="
docker exec b3d-s3 sh -c 'for d in /var/lib/b3d/agents/s*; do [ -d "$d" ] || continue; echo "  $(basename $d) $(cat $d/MARK3.txt 2>/dev/null || echo none)"; done'

echo
echo "=== whole agentd.log tail ==="
docker exec b3d-s3 sh -c 'tail -8 /opt/b3d/log/agentd.log 2>/dev/null'

docker rm -f b3d-s3 >/dev/null 2>&1; rm -rf "$SEED"
REMOTE
