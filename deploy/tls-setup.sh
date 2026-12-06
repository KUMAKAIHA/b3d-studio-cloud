#!/bin/bash
# HTTPS is mandatory, not optional.
#
# crossOriginIsolated is only ever true in a SECURE CONTEXT. http://<lan-ip>
# is not one, so SharedArrayBuffer does not exist and the wasm build's pthread
# bootstrap dies with:
#   DataCloneError: SharedArrayBuffer transfer requires self.crossOriginIsolated
#
# Measured: identical headers over http -> crossOriginIsolated=false;
#           the same over https -> true.
set -eu
CN="${CN:-192.168.100.211}"
DIR=/etc/nginx/b3d-tls
mkdir -p "$DIR"
cd "$DIR"

if [ ! -f server.crt ]; then
  openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
    -keyout server.key -out server.crt \
    -subj "/CN=$CN" \
    -addext "subjectAltName=IP:$CN,IP:127.0.0.1,DNS:localhost" 2>&1 | tail -2
  chmod 600 server.key
fi

cat > /etc/nginx/sites-available/b3d <<'CONF'
# b3d — private web BambuStudio over HTTPS.
#
# The wasm build uses pthreads. crossOriginIsolated (and therefore
# SharedArrayBuffer) only exists in a secure context, so plain http on a LAN IP
# can never work. TLS + COOP/COEP + CORP are all required.
server {
    listen 8100 ssl http2;
    listen [::]:8100 ssl http2;
    server_name _;

    ssl_certificate     /etc/nginx/b3d-tls/server.crt;
    ssl_certificate_key /etc/nginx/b3d-tls/server.key;
    ssl_protocols       TLSv1.2 TLSv1.3;
    ssl_session_cache   shared:b3dssl:4m;

    root /opt/b3d/www;
    index index.html;

    client_max_body_size 0;
    gzip off;
    sendfile on;
    tcp_nopush on;

    add_header Cross-Origin-Opener-Policy   "same-origin"  always;
    add_header Cross-Origin-Embedder-Policy "require-corp" always;
    add_header Cross-Origin-Resource-Policy "cross-origin" always;

    location / {
        try_files $uri $uri/ /index.html;
        add_header Cross-Origin-Opener-Policy   "same-origin"  always;
        add_header Cross-Origin-Embedder-Policy "require-corp" always;
        add_header Cross-Origin-Resource-Policy "cross-origin" always;
        add_header Cache-Control "no-cache" always;
    }

    location ~* \.(js|mjs)$ {
        add_header Cross-Origin-Opener-Policy   "same-origin"  always;
        add_header Cross-Origin-Embedder-Policy "require-corp" always;
        add_header Cross-Origin-Resource-Policy "cross-origin" always;
        add_header Cache-Control "no-cache" always;
        default_type application/javascript;
    }

    location ~* \.(wasm|data)$ {
        add_header Cross-Origin-Opener-Policy   "same-origin"  always;
        add_header Cross-Origin-Embedder-Policy "require-corp" always;
        add_header Cross-Origin-Resource-Policy "cross-origin" always;
        add_header Cache-Control "public, max-age=2592000, immutable" always;
        types { application/wasm wasm; application/octet-stream data; }
        default_type application/octet-stream;
    }

    location = /healthz {
        access_log off;
        add_header Content-Type text/plain;
        return 200 "ok\n";
    }
}

# Plain http on the same port, only to redirect people who typed http://
server {
    listen 8101;
    listen [::]:8101;
    server_name _;
    return 301 https://$host:8100$request_uri;
}
CONF

nginx -t
systemctl reload nginx
echo "TLS-READY"
curl -sk -o /dev/null -w 'healthz=%{http_code}\n' https://127.0.0.1:8100/healthz
curl -skI https://127.0.0.1:8100/ | grep -iE 'HTTP|cross'
