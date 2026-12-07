#!/bin/bash
# In fetch mode, does nginx serve the resources pages that the app requests?
# This is the specific thing that would 404 if the unpack landed somewhere else.
set -u
cd "C:/Users/Admin/Documents/deepseek-harness/default-workspace"
K=./.secrets/forxshell

ssh -i "$K" -p 22022 -o StrictHostKeyChecking=no root@192.168.100.211 "bash -s" <<'REMOTE'
set -u
GW=$(docker network inspect bridge --format "{{(index .IPAM.Config 0).Gateway}}")
docker rm -f b3d-res >/dev/null 2>&1
docker run -d --name b3d-res -p 8196:8100 \
  -v /opt/b3d/container-agents:/var/lib/b3d \
  -v /opt/b3d/tls:/etc/nginx/b3d-tls \
  -e B3D_HOST=192.168.100.211 \
  -e B3D_SITE_URL="http://$GW:8903/current.tar.gz" \
  ghcr.io/kumakaiha/b3d-studio-cloud:latest >/dev/null

for i in $(seq 1 90); do
  c=$(curl -sk -o /dev/null -w "%{http_code}" https://127.0.0.1:8196/healthz 2>/dev/null || echo 000)
  [ "$c" = "200" ] && { echo "  up after ${i}s"; break; }
  sleep 1
done

echo
echo "=== the pages the app really requests ==="
for p in /bambu/resources/web/homepage3/home.html \
         /bambu/resources/web/homepage3/left.html \
         /bambu/resources/web/homepage3/css/common.css \
         /resources/web/device_page/dist/index.html; do
  printf "  %-56s " "$p"
  curl -sk -o /dev/null -w "%{http_code}\n" "https://127.0.0.1:8196$p"
done

echo
echo "=== where did it unpack? ==="
docker exec b3d-res sh -c "ls /opt/b3d/www | head -4; echo ---; ls /opt/b3d/www/resources/web 2>/dev/null | wc -l"

docker rm -f b3d-res >/dev/null 2>&1 && echo "  cleaned up"
REMOTE