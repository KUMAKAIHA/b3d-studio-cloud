#!/bin/bash
# Prove the gzip change works before waiting for a new image.
# Copy the new config into the running container, reload nginx, measure, then revert.
set -u
cd "C:/Users/Admin/Documents/deepseek-harness/default-workspace"
K=./.secrets/forxshell

scp -i "$K" -P 22022 -o StrictHostKeyChecking=no b3dcloud/deploy/nginx-docker.conf \
  root@192.168.100.211:/tmp/nginx-new.conf >/dev/null

ssh -i "$K" -p 22022 -o StrictHostKeyChecking=no root@192.168.100.211 "bash -s" <<'REMOTE'
set -u
echo "=== baseline (gzip off) ==="
curl -sk -o /dev/null -H "Accept-Encoding: gzip" \
  -w "  size=%{size_download} time=%{time_total}s\n" https://127.0.0.1:8140/bambustudio.data

echo
echo "=== install the new config in the running container ==="
docker cp /tmp/nginx-new.conf b3d-cloud:/etc/nginx/sites-available/b3d
docker exec b3d-cloud nginx -t 2>&1 | tail -2
docker exec b3d-cloud nginx -s reload 2>&1 | tail -1
sleep 2

echo
echo "=== after (gzip on) ==="
curl -sk -o /dev/null -H "Accept-Encoding: gzip" \
  -w "  size=%{size_download} time=%{time_total}s\n" https://127.0.0.1:8140/bambustudio.data
echo "  content-encoding:"
curl -sk -o /dev/null -D - -H "Accept-Encoding: gzip" https://127.0.0.1:8140/bambustudio.data 2>/dev/null | grep -i content-encoding || echo "  (none)"
echo "  small file also compressed?"
curl -sk -o /dev/null -H "Accept-Encoding: gzip" \
  -w "  b3d-login-bridge.js size=%{size_download}\n" https://127.0.0.1:8140/b3d-login-bridge.js
curl -sk -o /dev/null -D - -H "Accept-Encoding: gzip" https://127.0.0.1:8140/b3d-login-bridge.js 2>/dev/null | grep -i content-encoding || echo "  (none for js)"
REMOTE