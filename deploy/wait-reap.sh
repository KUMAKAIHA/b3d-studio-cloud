#!/bin/bash
# Do idle children actually get reaped? Poll for 150 s and report the trend.
set -u
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"
S=root@192.168.100.211

ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no $S "bash -s" <<'REMOTE'
set -u
echo "=== open 5 sessions then let everything idle ==="
python3 - <<'PY'
import socket, ssl, threading, time
ctx = ssl.create_default_context(); ctx.check_hostname=False; ctx.verify_mode=ssl.CERT_NONE
def one(n):
    try:
        s = ctx.wrap_socket(socket.create_connection(("127.0.0.1",8140), timeout=8), server_hostname="h")
        s.send(b"GET /cloud HTTP/1.1\r\nHost: h\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\nSec-WebSocket-Version: 13\r\n\r\n")
        s.recv(4096); time.sleep(2); s.close()
    except Exception: pass
ts = [threading.Thread(target=one, args=(i,)) for i in range(5)]
[t.start() for t in ts]; [t.join() for t in ts]
print("  5 sessions opened and closed")
PY

echo
echo "=== poll for 150 s ==="
for t in 0 15 30 60 90 120 150; do
  sleep 15 2>/dev/null || true
  n=$(docker exec b3d-cloud sh -c 'pgrep -c b3d-agentd' 2>/dev/null | tr -d '[:space:]')
  echo "  t=+${t}s  agentd=$n"
done

echo
echo "=== memory trend ==="
docker stats --no-stream --format '  {{.Name}} {{.MemUsage}}' b3d-cloud
echo
echo "=== live children now ==="
docker exec b3d-cloud sh -c 'ps -o pid,etimes,cmd 2>/dev/null | grep [b]3d-agentd | head -12'
REMOTE
