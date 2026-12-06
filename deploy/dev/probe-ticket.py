import socket, json, sys

TAB = chr(9)
SOCK = '/run/b3d/agentd.sock'

def call(cmd, payload='', timeout=15):
    s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    s.settimeout(timeout)
    s.connect(SOCK)
    s.sendall(('1' + TAB + cmd + TAB + payload + chr(10)).encode())
    buf = b''
    while chr(10).encode() not in buf:
        chunk = s.recv(8192)
        if not chunk:
            break
        buf += chunk
    s.close()
    line = buf.split(chr(10).encode())[0].decode(errors='replace')
    parts = line.split(TAB)
    if len(parts) >= 2 and parts[1] == 'ok':
        return 'OK:' + TAB.join(parts[2:])
    if len(parts) >= 3 and parts[1] == 'err':
        return 'ERR:' + TAB.join(parts[2:])
    return line

print('is_login  ->', call('is_login'))
print('version   ->', call('version'))
# a deliberately invalid ticket: the plugin must reject it, not hang
print('ticket_login(invalid) ->', call('ticket_login', 'not-a-real-ticket-0000', 45))
print('is_login  ->', call('is_login'))