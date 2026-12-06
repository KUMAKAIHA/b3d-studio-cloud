#!/bin/bash
# The gateway has a hand-rolled RFC6455 implementation. A real browser opens one
# socket per tab; a handful of tabs plus reconnects is the realistic load. This
# checks it does not leak sessions or wedge under that.
set -u
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"
S=root@192.168.100.211

ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no $S "bash -s" <<'REMOTE'
set -u
echo "=== baseline ==="
docker exec b3d-cloud sh -c 'echo "  agentd=$(pgrep -c b3d-agentd) sessions=$(ls /var/lib/b3d/agents | wc -l)"'

echo
echo "=== 8 sequential connect/close cycles (like reloading a tab) ==="
python3 - <<'PY'
import socket, ssl, time
ctx = ssl.create_default_context(); ctx.check_hostname=False; ctx.verify_mode=ssl.CERT_NONE
ok = 0
for i in range(8):
    try:
        s = ctx.wrap_socket(socket.create_connection(("127.0.0.1",8140), timeout=8), server_hostname="h")
        s.send(b"GET /cloud HTTP/1.1\r\nHost: h\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\nSec-WebSocket-Version: 13\r\n\r\n")
        h = s.recv(4096)
        if b"101" in h: ok += 1
        s.close()
    except Exception as e:
        print(f"  cycle {i}: {str(e)[:50]}")
    time.sleep(0.4)
print(f"  successful upgrades: {ok}/8")
PY
sleep 2

echo
echo "=== after cycles (children should be reaped or capped) ==="
docker exec b3d-cloud sh -c 'echo "  agentd=$(pgrep -c b3d-agentd) sessions=$(ls /var/lib/b3d/agents | wc -l)"'

echo
echo "=== memory after ==="
docker stats --no-stream --format '  {{.Name}} {{.MemUsage}}' b3d-cloud

echo
echo "=== 4 concurrent, then close all ==="
python3 - <<'PY'
import socket, ssl, threading, time
ctx = ssl.create_default_context(); ctx.check_hostname=False; ctx.verify_mode=ssl.CERT_NONE
res = {}
def one(n):
    try:
        s = ctx.wrap_socket(socket.create_connection(("127.0.0.1",8140), timeout=8), server_hostname="h")
        s.send(b"GET /cloud HTTP/1.1\r\nHost: h\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\nSec-WebSocket-Version: 13\r\n\r\n")
        res[n] = "101" if b"101" in s.recv(4096) else "no"
        time.sleep(4); s.close()
    except Exception as e:
        res[n] = str(e)[:30]
ts = [threading.Thread(target=one, args=(i,)) for i in range(4)]
[t.start() for t in ts]
time.sleep(2)
print("  concurrent:", res)
[t.join() for t in ts]
PY
sleep 3

echo
echo "=== after concurrency ==="
docker exec b3d-cloud sh -c 'echo "  agentd=$(pgrep -c b3d-agentd)"'
docker stats --no-stream --format '  {{.Name}} {{.MemUsage}}' b3d-cloud

echo
echo "=== gateway errors? ==="
docker exec b3d-cloud sh -c 'grep -ic "error\|exception" /var/log/nginx/error.log 2>/dev/null || echo 0'

echo
echo "=== app still healthy ==="
curl -sk -o /dev/null -w "  healthz=%{http_code}\n" https://127.0.0.1:8140/healthz
REMOTE
