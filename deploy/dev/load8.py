import socket, ssl, threading, time
ctx = ssl.create_default_context()
ctx.check_hostname = False
ctx.verify_mode = ssl.CERT_NONE
held = []
lat = {}

def one(n):
    t0 = time.time()
    try:
        s = ctx.wrap_socket(socket.create_connection(("127.0.0.1", 8140), timeout=15),
                            server_hostname="127.0.0.1")
        req = ("GET /cloud HTTP/1.1\r\n"
               "Host: 127.0.0.1\r\n"
               "Upgrade: websocket\r\n"
               "Connection: Upgrade\r\n"
               "Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\n"
               "Sec-WebSocket-Version: 13\r\n\r\n")
        s.send(req.encode())
        h = s.recv(2048)
        lat[n] = round((time.time() - t0) * 1000)
        if b"101" not in h:
            return
        held.append(s)
        time.sleep(8)
        s.close()
    except Exception as e:
        lat[n] = "err:" + str(e)[:30]

ts = [threading.Thread(target=one, args=(i,)) for i in range(8)]
[t.start() for t in ts]
time.sleep(3)
print("  handshakes:", lat)
print("  open now:", len(held))
[t.join() for t in ts]
