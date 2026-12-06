#!/bin/bash
# Soak: repeated connect/close cycles over a few minutes, watching for growth.
# A leak that only shows after many sessions would take the host down slowly, which is
# worse than a crash - nobody notices until it is out of memory.
set -u
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"

ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no root@192.168.100.211 "bash -s" <<'REMOTE'
set -u
sample() {
  docker stats --no-stream --format '{{.MemUsage}}' b3d-cloud | awk -F'/' '{print $1}'
}
children() { docker exec b3d-cloud sh -c 'pgrep -c b3d-agentd' 2>/dev/null | tr -d '[:space:]'; }

echo "=== baseline ==="
echo "  mem=$(sample)  agentd=$(children)"

for round in 1 2 3 4 5; do
  python3 - <<'PY' 2>/dev/null || true
import socket, ssl, threading, time
ctx = ssl.create_default_context(); ctx.check_hostname=False; ctx.verify_mode=ssl.CERT_NONE
def one(n):
    try:
        s = ctx.wrap_socket(socket.create_connection(("127.0.0.1",8140), timeout=8), server_hostname="h")
        s.send(b"GET /cloud HTTP/1.1
Host: h
Upgrade: websocket
Connection: Upgrade
Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==
Sec-WebSocket-Version: 13

")
        s.recv(2048); time.sleep(1.5); s.close()
    except Exception: pass
ts = [threading.Thread(target=one, args=(i,)) for i in range(6)]
[t.start() for t in ts]; [t.join() for t in ts]
PY
  sleep 18
  echo "  after round $round: mem=$(sample)  agentd=$(children)"
done

echo
echo "=== settle 30s then final ==="
sleep 30
echo "  mem=$(sample)  agentd=$(children)"
echo
echo "=== sessions on disk (should not grow unboundedly) ==="
docker exec b3d-cloud sh -c 'ls /var/lib/b3d/agents | wc -l'
echo
echo "=== health ==="
curl -sk -o /dev/null -w "  healthz=%{http_code}\n" https://127.0.0.1:8140/healthz
REMOTE
