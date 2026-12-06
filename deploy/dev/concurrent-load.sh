#!/bin/bash
# Eight simultaneous sessions - more than a household, less than a farm. What happens
# to memory, children and latency at that level? Nobody has measured it.
set -u
K="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"

ssh -i "$K" -p 22022 -o StrictHostKeyChecking=no root@192.168.100.211 "bash -s" <<'REMOTE'
set -u
mem() { docker stats --no-stream --format '{{.MemUsage}}' b3d-cloud | awk -F/ '{print $1}'; }
kids() { docker exec b3d-cloud sh -c 'pgrep -c b3d-agentd' 2>/dev/null | tr -d '[:space:]'; }

echo "=== baseline ==="
echo "  mem=$(mem)  children=$(kids)"

echo
echo "=== open 8 sessions and hold them ==="
python3 - <<'PY'
import socket, ssl, threading, time
ctx = ssl.create_default_context(); ctx.check_hostname=False; ctx.verify_mode=ssl.CERT_NONE
held = []
lat = {}
def one(n):
    t0 = time.time()
    try:
        s = ctx.wrap_socket(socket.create_connection(("127.0.0.1",8140), timeout=15), server_hostname="h")
        s.send(b"GET /cloud HTTP/1.1
Host: h
Upgrade: websocket
Connection: Upgrade
Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==
Sec-WebSocket-Version: 13

")
        h = s.recv(2048)
        lat[n] = round((time.time()-t0)*1000)
        if b"101" not in h: return
        held.append(s)
        time.sleep(6)
        s.close()
    except Exception as e:
        lat[n] = "err:" + str(e)[:30]
ts = [threading.Thread(target=one, args=(i,)) for i in range(8)]
[t.start() for t in ts]
time.sleep(3)
print("  handshake latency ms:", lat)
[t.join() for t in ts]
PY

echo
echo "=== during load ==="
echo "  mem=$(mem)  children=$(kids)"
echo "  concurrent http while cloud sessions are open:"
for i in 1 2 3; do
  curl -sk -o /dev/null -w "    / -> %{http_code} in %{time_total}s\n" https://127.0.0.1:8140/
done

echo
echo "=== settle 25s ==="
sleep 25
echo "  mem=$(mem)  children=$(kids)"
curl -sk -o /dev/null -w "  healthz=%{http_code}\n" https://127.0.0.1:8140/healthz
REMOTE
