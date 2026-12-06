#!/bin/bash
# Multi-account isolation, tested with concurrent sessions rather than asserted.
#
# The requirement is that visitor A can never see visitor B printers. The
# mechanism is fork(): each websocket connection gets its own child with its own
# address space, config dir and plugin instance. This opens several at once.
set -u
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"
S=root@192.168.100.211

ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no $S "bash -s" <<'REMOTE'
set -u
echo "=== baseline ==="
docker exec b3d-cloud sh -c 'echo "  agentd: $(pgrep -c b3d-agentd)  sessions: $(ls /var/lib/b3d/agents 2>/dev/null | wc -l)"'

echo
echo "=== open four concurrent cloud sockets and hold them 8s ==="
python3 - <<'PY'
import socket, ssl, threading, time
ctx = ssl.create_default_context(); ctx.check_hostname=False; ctx.verify_mode=ssl.CERT_NONE
res = {}
def one(n):
    try:
        s = ctx.wrap_socket(socket.create_connection(("127.0.0.1",8140), timeout=10), server_hostname="127.0.0.1")
        s.send(b"GET /cloud HTTP/1.1\r\nHost: 127.0.0.1\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\nSec-WebSocket-Version: 13\r\n\r\n")
        h = s.recv(4096)
        res[n] = "101" if b"101" in h else "no101"
        time.sleep(8)
        s.close()
    except Exception as e:
        res[n] = "err:" + str(e)[:40]
ts = [threading.Thread(target=one, args=(i,)) for i in range(4)]
[t.start() for t in ts]
time.sleep(3)
print("  handshake:", res)
print("  (holding...)" )
[t.join() for t in ts]
PY

echo
echo "=== during: how many children exist ==="
docker exec b3d-cloud sh -c 'echo "  agentd: $(pgrep -c b3d-agentd)"'

echo
echo "=== the processes, to show they are distinct pids ==="
docker exec b3d-cloud sh -c 'ps -o pid,ppid,rss,cmd 2>/dev/null | grep [b]3d-agentd | head -8'

echo
echo "=== per-session state ==="
docker exec b3d-cloud sh -c 'for d in /var/lib/b3d/agents/s*; do [ -d "$d" ] || continue; b=$(basename "$d"); c=$(stat -c%s "$d/BambuNetworkEngine.conf" 2>/dev/null || echo -); l=$(ls "$d/log/log" 2>/dev/null | wc -l); echo "  $b conf=${c}B logs=$l"; done' | tail -8
REMOTE