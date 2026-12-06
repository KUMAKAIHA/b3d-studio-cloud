#!/bin/bash
# Start the three daemons in the right order and keep the container alive.
set -u

: "${B3D_COUNTRY:=CN}"
export B3D_COUNTRY

echo "[b3d] plugin: $(ls /opt/b3d/plugin/*.so 2>/dev/null | wc -l) shared objects"
if [ ! -f /opt/b3d/plugin/libbambu_networking.so ]; then
  echo "[b3d] WARNING: no network plugin; the GUI will run LAN-only"
fi
if [ ! -f /opt/b3d/www/bambustudio.wasm ]; then
  echo "[b3d] WARNING: no GUI bundle in /opt/b3d/www"
fi

# TLS: self-signed unless the operator mounts their own.
if [ ! -f /etc/nginx/b3d-tls/server.crt ]; then
  echo "[b3d] generating self-signed certificate"
  mkdir -p /etc/nginx/b3d-tls
  openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
    -keyout /etc/nginx/b3d-tls/server.key \
    -out    /etc/nginx/b3d-tls/server.crt \
    -subj   "/CN=${B3D_HOST:-b3d}" \
    -addext "subjectAltName=DNS:localhost,IP:127.0.0.1${B3D_HOST:+,IP:$B3D_HOST}" 2>/dev/null
  chmod 600 /etc/nginx/b3d-tls/server.key
fi

# Inject the login bridge into whatever bundle got mounted.
HTML=/opt/b3d/www/index.html
if [ -f "$HTML" ] && ! grep -q 'b3d-login-bridge.js' "$HTML"; then
  sed -i 's#<body\([^>]*\)>#<body\1><script src=b3d-login-bridge.js></script>#' "$HTML"
  echo "[b3d] login bridge injected"
fi

mkdir -p /run/b3d /var/lib/b3d/agents /opt/b3d/log
chmod 755 /run/b3d

echo "[b3d] starting agentd"
B3D_LOGFILE=/opt/b3d/log/agentd.log /usr/local/bin/b3d-agentd \
  /run/b3d/agentd.sock /opt/b3d/plugin/libbambu_networking.so /var/lib/b3d/agents &
APID=$!

for i in $(seq 1 100); do [ -S /run/b3d/agentd.sock ] && break; sleep 0.2; done
if [ -S /run/b3d/agentd.sock ]; then echo "[b3d] agentd ready"; else echo "[b3d] agentd FAILED"; fi

echo "[b3d] starting gateway"
AGENTD_SOCK=/run/b3d/agentd.sock PORT=8200 node /opt/b3d/gateway.mjs &
GPID=$!

echo "[b3d] starting login callback server"
LOGIN_PORT=13618 GATEWAY_SOCK=http://127.0.0.1:8200 node /opt/b3d/login.mjs &
LPID=$!

echo "[b3d] starting nginx"
nginx -g 'daemon off;' &
NPID=$!

# If any daemon dies, take the container down so the orchestrator restarts it.
wait -n $APID $GPID $LPID $NPID
echo "[b3d] a daemon exited; shutting down"
kill $APID $GPID $LPID $NPID 2>/dev/null
wait 2>/dev/null
exit 1
