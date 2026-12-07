import socket, ssl, base64, os
ctx = ssl.create_default_context(); ctx.check_hostname=False; ctx.verify_mode=ssl.CERT_NONE
CRLF = chr(13) + chr(10)
HOST = "192.168.100.202"; PORT = 8098
def probe(path, cookie=None):
    s = ctx.wrap_socket(socket.create_connection((HOST, PORT), timeout=12), server_hostname=HOST)
    key = base64.b64encode(os.urandom(16)).decode()
    req = ("GET " + path + " HTTP/1.1" + CRLF + "Host: " + HOST + CRLF +
           "Upgrade: websocket" + CRLF + "Connection: Upgrade" + CRLF +
           "Sec-WebSocket-Key: " + key + CRLF + "Sec-WebSocket-Version: 13" + CRLF)
    if cookie: req += "Cookie: " + cookie + CRLF
    req += CRLF
    try:
        s.send(req.encode())
        head = s.recv(4096)
        first = head.split(b"\r\n")[0].decode(errors="replace")
        print("  %-14s %s" % (path, first))
        if b"302" in head or b"401" in head:
            for line in head.split(b"\r\n"):
                if line.lower().startswith(b"location:"):
                    print("      -> " + line.decode(errors="replace"))
    except Exception as e:
        print("  %-14s ERROR %s" % (path, e))
    finally:
        s.close()
print("=== websocket without a cookie ===")
probe("/cloud")
print("=== with a valid cookie ===")
import subprocess
ck = open("/tmp/wscookie.txt").read().strip() if os.path.exists("/tmp/wscookie.txt") else None
probe("/cloud", ck)