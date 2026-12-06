#!/bin/bash
# The container is crash-looping because of an invalid nginx condition I introduced.
# Restore service from the previous working image before anything else.
set -u
K="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"

ssh -i "$K" -p 22022 -o StrictHostKeyChecking=no root@192.168.100.211 "bash -s" <<'REMOTE'
set -u
echo "=== state ==="
docker ps -a --filter name=b3d-cloud --format '  {{.Names}} {{.Status}}'

echo
echo "=== running image vs available images ==="
docker inspect b3d-cloud --format '  running: {{.Image}}' 2>/dev/null || echo "  (not running)"
docker images --format '  {{.ID}} {{.CreatedAt}}' ghcr.io/kumakaiha/b3d-studio-cloud | head -4

echo
echo "=== stop, restore the previous good image, start ==="
docker rm -f b3d-cloud >/dev/null 2>&1
PREV=$(docker images --format '{{.ID}} {{.CreatedAt}}' ghcr.io/kumakaiha/b3d-studio-cloud | sort -k2 -r | sed -n '2p' | awk '{print $1}')
echo "  previous image: ${PREV:0:19}"
docker run -d --name b3d-cloud --restart unless-stopped \
  -p 8140:8100 -p 8141:8101 \
  -v /opt/b3d/www:/opt/b3d/www \
  -v /opt/b3d/container-agents:/var/lib/b3d \
  -v /opt/b3d/tls:/etc/nginx/b3d-tls \
  -e B3D_HOST=192.168.100.211 \
  "$PREV" >/dev/null

for i in $(seq 1 60); do
  c=$(curl -sk -o /dev/null -w '%{http_code}' https://127.0.0.1:8140/healthz 2>/dev/null || echo 000)
  [ "$c" = "200" ] && { echo "  healthy after $i seconds"; break; }
  sleep 1
done

echo
echo "=== verify ==="
docker ps --filter name=b3d-cloud --format '  {{.Names}} {{.Status}}'
for p in / /favicon.ico /healthz; do
  printf "  %-16s " "$p"; curl -sk -o /dev/null -w "%{http_code}\n" "https://127.0.0.1:8140$p"
done
docker logs b3d-cloud 2>&1 | grep -cE 'emerg|invalid condition' | sed 's/^/  nginx errors: /'
REMOTE
