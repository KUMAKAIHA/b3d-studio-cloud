#!/bin/bash
# Start the login callback server and expose it through nginx.
set -u
pkill -f 'b3d/login.mjs' 2>/dev/null
sleep 0.3
LOGIN_PORT=13618 GATEWAY_SOCK=http://127.0.0.1:8200 \
  nohup node /opt/b3d/login.mjs > /opt/b3d/log/login.log 2>&1 &
sleep 1.5
echo "=== login server ==="
curl -s -o /dev/null -w '  healthz   %{http_code}\n' http://127.0.0.1:13618/healthz
curl -s -o /dev/null -w '  status    %{http_code}\n' http://127.0.0.1:13618/status
curl -s http://127.0.0.1:13618/status

echo "=== via nginx (same origin as the app) ==="
bash /opt/patch-login-nginx.sh 2>&1 | tail -3
curl -sk -o /dev/null -w '  /cloud-login/status %{http_code}\n' https://127.0.0.1:8100/cloud-login/status
curl -sk https://127.0.0.1:8100/cloud-login/status

echo "=== the get_localhost_url handshake ==="
curl -sk 'https://127.0.0.1:8100/cloud-login/get_localhost_url'
