#!/bin/bash
# b3d vhost: HTTPS + cross-origin isolation + same-origin Bambu API proxy.
#
# Three things are load-bearing and each was verified by a failing run:
#   1. HTTPS.  crossOriginIsolated (hence SharedArrayBuffer) only exists in a
#      secure context. http://<lan-ip> is not one.
#   2. COOP+COEP+CORP on every route. A single route without them makes the
#      whole page non-isolated.
#   3. `^~` on the API proxy. A plain prefix loses to the \.(js|data)$ regex
#      locations and the request falls through to index.html.
set -eu
CN="${CN:-192.168.100.211}"
DIR=/etc/nginx/b3d-tls
mkdir -p "$DIR"; cd "$DIR"

if [ ! -f server.crt ]; then
  openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
    -keyout server.key -out server.crt -subj "/CN=$CN" \
    -addext "subjectAltName=IP:$CN,IP:127.0.0.1,DNS:localhost" 2>/dev/null
  chmod 600 server.key
fi

cat > /etc/nginx/sites-available/b3d <<'CONF'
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

    # ^~ beats the regex locations below. Without it the API call is swallowed
    # by try_files and returns index.html (observed: 200 with an HTML body).
    location ^~ /bambu-api/ {
        proxy_pass https://api.bambulab.cn/;
        proxy_http_version 1.1;
        proxy_ssl_server_name on;
        proxy_ssl_name api.bambulab.cn;
        proxy_set_header Host api.bambulab.cn;
        proxy_set_header X-BBL-Client-Type "slicer";
        proxy_set_header X-BBL-Client-Name "BambuStudio";
        proxy_set_header X-BBL-OS-Type     "linux";
        proxy_buffering off;
        proxy_read_timeout 180s;
        add_header Cross-Origin-Opener-Policy   "same-origin"  always;
        add_header Cross-Origin-Embedder-Policy "require-corp" always;
        add_header Cross-Origin-Resource-Policy "cross-origin" always;
        add_header Cache-Control "no-store" always;
    }

    location ^~ /makerworld/ {
        proxy_pass https://makerworld.com/;
        proxy_http_version 1.1;
        proxy_ssl_server_name on;
        proxy_ssl_name makerworld.com;
        proxy_set_header Host makerworld.com;
        proxy_buffering off;
        add_header Cross-Origin-Opener-Policy   "same-origin"  always;
        add_header Cross-Origin-Embedder-Policy "require-corp" always;
        add_header Cross-Origin-Resource-Policy "cross-origin" always;
    }

    location = /healthz {
        access_log off;
        add_header Content-Type text/plain;
        return 200 "ok\n";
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

    location / {
        try_files $uri $uri/ /index.html;
        add_header Cross-Origin-Opener-Policy   "same-origin"  always;
        add_header Cross-Origin-Embedder-Policy "require-corp" always;
        add_header Cross-Origin-Resource-Policy "cross-origin" always;
        add_header Cache-Control "no-cache" always;
    }
}

server {
    listen 8101;
    listen [::]:8101;
    server_name _;
    return 301 https://$host:8100$request_uri;
}
CONF

nginx -t && systemctl reload nginx && echo RELOADED
echo "=== proxy probe ==="
curl -sk -o /dev/null -w 'code=%{http_code} bytes=%{size_download} type=%{content_type}\n' \
  'https://127.0.0.1:8100/bambu-api/v1/iot-service/api/slicer/resource?slicer/plugins/cloud=02.09.02.00'
curl -sk 'https://127.0.0.1:8100/bambu-api/v1/iot-service/api/slicer/resource?slicer/plugins/cloud=02.09.02.00' | head -c 260
echo
