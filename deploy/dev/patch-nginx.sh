#!/bin/bash
# Insert the proxy locations into the b3d vhost, idempotently.
set -eu
CONF=/etc/nginx/sites-available/b3d
SNIP=/opt/proxy-snippet.conf
if grep -q '/bambu-api/' "$CONF"; then
  echo "already patched"
else
  # insert before the healthz location
  awk -v snip="$(cat "$SNIP")" '
    /location = \/healthz/ && !done { print snip; done=1 }
    { print }
  ' "$CONF" > /tmp/b3d.new && mv /tmp/b3d.new "$CONF"
  echo "patched"
fi
nginx -t && systemctl reload nginx && echo RELOADED
echo "=== probe through our own origin ==="
curl -sk -o /dev/null -w 'proxy=%{http_code} bytes=%{size_download}\n' \
  'https://127.0.0.1:8100/bambu-api/v1/iot-service/api/slicer/resource?slicer/plugins/cloud=02.09.02.00'
curl -sk 'https://127.0.0.1:8100/bambu-api/v1/iot-service/api/slicer/resource?slicer/plugins/cloud=02.09.02.00' | head -c 300
echo
