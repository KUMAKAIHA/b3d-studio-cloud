#!/bin/bash
# The acceptance checks that "/cloud" appears in the JS. That proves the string is there,
# not that the gateway accepts a websocket on it. Check the endpoint itself.
set -u
K="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"

ssh -i "$K" -p 22022 -o StrictHostKeyChecking=no root@192.168.100.211 "bash -s" <<'REMOTE'
set -u
echo "=== does /cloud upgrade over TLS the way the page will? ==="
python3 - <<'PY'
import socket, ssl
ctx = ssl.create_default_context(); ctx.check_hostname=False; ctx.verify_mode=ssl.CERT_NONE
try:
    s = ctx.wrap_socket(socket.create_connection(("127.0.0.1",8140), timeout=10), server_hostname="127.0.0.1")
    s.send(b"GET /cloud HTTP/1.1
Host: 127.0.0.1
Upgrade: websocket
Connection: Upgrade
Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==
Sec-WebSocket-Version: 13

")
    h = s.recv(4096)
    first = h.split(b"
")[0].decode(errors="replace")
    print("  status line:", first)
    print("  upgraded:", "yes" if b"101" in h else "NO")
    s.close()
except Exception as e:
    print("  error:", str(e)[:80])
PY

echo
echo "=== and does a request on it get an answer from agentd? ==="
echo "  (the page does exactly this: send {id,cmd}, expect {type:reply})"
python3 - <<'PY'
import socket, ssl, json, base64, os
ctx = ssl.create_default_context(); ctx.check_hostname=False; ctx.verify_mode=ssl.CERT_NONE
try:
    s = ctx.wrap_socket(socket.create_connection(("127.0.0.1",8140), timeout=10), server_hostname="127.0.0.1")
    key = base64.b64encode(os.urandom(16)).decode()
    s.send(("GET /cloud HTTP/1.1
Host: h
Upgrade: websocket
Connection: Upgrade
"
            "Sec-WebSocket-Key: " + key + "
Sec-WebSocket-Version: 13

").encode())
    if b"101" not in s.recv(4096):
        print("  no upgrade"); raise SystemExit
    def frame(payload):
        b = payload.encode()
        mask = os.urandom(4)
        hdr = bytes([0x81, 0x80 | len(b)]) + mask
        return hdr + bytes(c ^ mask[i % 4] for i, c in enumerate(b))
    s.send(frame(json.dumps({"id": "1", "cmd": "version", "payload": ""})))
    s.settimeout(10)
    data = s.recv(4096)
    print("  raw reply bytes:", len(data))
    txt = data.decode(errors="replace")
    print("  contains 02.09.02.:", "02.09.02." in txt)
    s.close()
except Exception as e:
    print("  error:", str(e)[:80])
PY
REMOTE
