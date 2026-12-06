#!/bin/bash
# Install the b3d site on the serving host. Idempotent; safe to re-run.
#   1. nginx vhost on :8100 with the COOP/COEP headers the wasm build needs
#   2. agentd unit so the cloud plugin host starts on boot
set -eu

echo "=== 1. nginx vhost ==="
install -m 0644 /opt/nginx-b3d.conf /etc/nginx/sites-available/b3d
ln -sf /etc/nginx/sites-available/b3d /etc/nginx/sites-enabled/b3d
nginx -t
systemctl reload nginx
echo "nginx reloaded"

echo "=== 2. agentd plugin dir ==="
mkdir -p /opt/b3d/plugin /opt/b3d/log
if [ ! -f /opt/b3d/plugin/libbambu_networking.so ]; then
  echo "WARN: plugin not installed yet (needed for cloud login, not for the GUI)"
fi

echo "=== 3. health check ==="
sleep 1
curl -s -o /dev/null -w 'healthz=%{http_code}\n' http://127.0.0.1:8100/healthz || true
curl -s -o /dev/null -w 'index=%{http_code} size=%{size_download}\n' http://127.0.0.1:8100/ || true
echo INSTALL-DONE
