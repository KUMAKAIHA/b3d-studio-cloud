#!/bin/bash
# Confirm the running container is actually healthy and the config is the reverted one.
set -u
K="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"

ssh -i "$K" -p 22022 -o StrictHostKeyChecking=no root@192.168.100.211 "bash -s" <<'REMOTE'
set -u
echo "=== container health after settling ==="
sleep 5
docker ps --filter name=b3d-cloud --format '  {{.Names}} {{.Status}}'

echo
echo "=== the healthz block in the running container ==="
docker exec b3d-cloud sh -c 'sed -n "/healthz/,/}/p" /etc/nginx/sites-available/b3d | head -8'

echo
echo "=== nginx config test inside ==="
docker exec b3d-cloud nginx -t 2>&1 | tail -2

echo
echo "=== full path check ==="
for p in / /favicon.ico /bambustudio.wasm /cloud-login/status /healthz \
         /bambu/resources/web/homepage3/home.html; do
  printf "  %-46s " "$p"; curl -sk -o /dev/null -w "%{http_code}\n" "https://127.0.0.1:8140$p"
done

echo
echo "=== cloud answers ==="
docker cp /tmp/probe-cloud.js b3d-cloud:/tmp/p.js 2>/dev/null
docker exec b3d-cloud node /tmp/p.js 2>&1 | head -4
REMOTE
