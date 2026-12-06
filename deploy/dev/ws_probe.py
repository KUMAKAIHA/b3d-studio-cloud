import socket, ssl, json, base64, os, sys

TAB = chr(9)
CRLF = chr(13) + chr(10)
ctx = ssl.create_default_context()
ctx.check_hostname = False
ctx.verify_mode = ssl.CERT_NONE

def upgrade(path):
    s = ctx.wrap_socket(socket.create_connection(("127.0.0.1", 8140), timeout=10),
                        server_hostname="127.0.0.1")
    key = base64.b64encode(os.urandom(16)).decode()
    req = ("GET " + path + " HTTP/1.1" + CRLF +
           "Host: h" + CRLF +
           "Upgrade: websocket" + CRLF +
           "Connection: Upgrade" + CRLF +
           "Sec-WebSocket-Key: " + key + CRLF +
           "Sec-WebSocket-Version: 13" + CRLF + CRLF)
    s.send(req.encode())
    head = s.recv(4096)
    return s, head

print("=== 1. does /cloud upgrade? ===")
s, head = upgrade("/cloud")
print("  status:", head.split(b"\r\n")[0].decode(errors="replace"))
print("  upgraded:", "yes" if b"101" in head else "NO")
s.close()

print()
print("=== 2. does a command get an answer through it? ===")
s, head = upgrade("/cloud")
if b"101" not in head:
    print("  no upgrade, stopping")
    sys.exit(1)

def frame(payload):
    b = payload.encode()
    mask = os.urandom(4)
    hdr = bytes([0x81, 0x80 | len(b)]) + mask
    return hdr + bytes(c ^ mask[i % 4] for i, c in enumerate(b))

s.send(frame(json.dumps({"id": "1", "cmd": "version", "payload": ""})))
s.settimeout(12)
try:
    data = s.recv(8192)
    txt = data.decode(errors="replace")
    print("  reply bytes:", len(data))
    print("  has version string:", "02.09.02." in txt)
    print("  snippet:", txt[-120:].replace("\x00", ""))
except Exception as e:
    print("  recv error:", str(e)[:80])
s.close()