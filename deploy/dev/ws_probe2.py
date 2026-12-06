import socket, ssl, json, base64, os, sys, time

CRLF = chr(13) + chr(10)
ctx = ssl.create_default_context()
ctx.check_hostname = False
ctx.verify_mode = ssl.CERT_NONE

s = ctx.wrap_socket(socket.create_connection(("127.0.0.1", 8140), timeout=10),
                    server_hostname="127.0.0.1")
key = base64.b64encode(os.urandom(16)).decode()
req = ("GET /cloud HTTP/1.1" + CRLF + "Host: h" + CRLF +
       "Upgrade: websocket" + CRLF + "Connection: Upgrade" + CRLF +
       "Sec-WebSocket-Key: " + key + CRLF +
       "Sec-WebSocket-Version: 13" + CRLF + CRLF)
s.send(req.encode())
head = s.recv(4096)
print("upgraded:", b"101" in head)

def frame(payload):
    b = payload.encode()
    mask = os.urandom(4)
    hdr = bytes([0x81, 0x80 | len(b)]) + mask
    return hdr + bytes(c ^ mask[i % 4] for i, c in enumerate(b))

# read the connected event first
time.sleep(0.5)
try:
    s.settimeout(3)
    first = s.recv(8192)
    print("event frame bytes:", len(first))
except Exception:
    print("no initial event")

# now send the command
s.send(frame(json.dumps({"id": "7", "cmd": "version", "payload": ""})))
print("sent version request")

# read for up to 12 seconds collecting frames
total = b""
s.settimeout(3)
deadline = time.time() + 12
while time.time() < deadline:
    try:
        chunk = s.recv(8192)
        if not chunk:
            break
        total += chunk
    except socket.timeout:
        continue
    except Exception as e:
        print("recv err:", str(e)[:60])
        break

txt = total.decode(errors="replace")
print("total bytes:", len(total))
print("has 02.09.02.:", "02.09.02." in txt)
print("has reply type:", chr(34) + "reply" + chr(34) in txt)
print("snippet:", txt.replace(chr(0), "")[-200:])
s.close()