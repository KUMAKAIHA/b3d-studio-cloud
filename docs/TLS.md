# TLS: why HTTPS is mandatory, and what the default cert costs you

## HTTPS is not optional

`crossOriginIsolated` only exists in a **secure context**. `http://<lan-ip>` is not
one, so `SharedArrayBuffer` is absent and the wasm pthread bootstrap dies:

```
DataCloneError: Failed to execute 'postMessage' on 'Worker':
SharedArrayBuffer transfer requires self.crossOriginIsolated
```

Measured, same headers, same build:

| URL | crossOriginIsolated |
|---|---|
| `http://192.168.100.211:8100/` | **false** |
| `https://192.168.100.211:8100/` | **true** |

No header combination fixes plain HTTP. This is a browser security-context rule.

## What the container ships

A self-signed certificate generated at first start:

```
subject = CN = <B3D_HOST>
SAN     = DNS:localhost, IP:127.0.0.1, IP:<B3D_HOST>
valid   10 years
```

Current deployment, verified:

```
subject      CN = 192.168.100.211
notBefore    Dec  6 19:50:14 2026 GMT
notAfter     Dec  3 19:50:14 2036 GMT
SAN          DNS:localhost, IP Address:127.0.0.1, IP Address:192.168.100.211
fingerprint  SHA256 8D:5D:9E:8F:72:5F:BB:40:58:E7:A1:63:70:6A:B1:3D:4E:89:F7:FD:22:D7:8D:35:91:B8:52:52:C6:81:25:15
```

`openssl x509 -checkip 192.168.100.211` -> **matches**. The certificate is correct;
it is simply not signed by a CA your browser already trusts.

## The cost, stated plainly

Every visitor sees "Your connection is not private" until they click through. On
Chrome the click-thru is available; on some managed devices it is blocked.

## Options, cheapest first

1. **Accept the warning once per browser.** Works, zero setup. Suitable for a
   single trusted user on a LAN.
2. **Install the cert as trusted** on the machines that need it
   (`/opt/b3d/tls/server.crt`). Removes the warning, no DNS or CA work.
3. **Real certificate + hostname.** Point a DNS name at 192.168.100.211 and issue
   from Let's Encrypt (DNS-01, since the host is not publicly reachable). Then
   mount the pair over `/etc/nginx/b3d-tls/` — the entrypoint leaves an existing
   cert alone.
4. **Reverse proxy with a public cert** in front of the container.

## Mounting your own

```
-v /path/to/fullchain.pem:/etc/nginx/b3d-tls/server.crt:ro
-v /path/to/privkey.pem:/etc/nginx/b3d-tls/server.key:ro
```

The entrypoint only generates a cert when `server.crt` is missing, so a mounted
pair wins.

## What is NOT a problem

- The wasm loads fine with an untrusted cert once the user proceeds.
- The cloud websocket is `wss://` to the same origin, so it inherits the same
  trust decision — one click covers both.
- The login popup goes to `https://bambulab.cn`, a real CA-signed site.
