#!/bin/bash
# Rehearse the fetched-bundle path with the current bundle, on a spare port.
# This exercises exactly what switch-to-release.sh will do, without touching production.
set -u
cd "C:/Users/Admin/Documents/deepseek-harness/default-workspace"
K=./.secrets/forxshell

ssh -i "$K" -p 22022 -o StrictHostKeyChecking=no root@192.168.100.211 "bash -s" <<'REMOTE'
set -u
echo "=== is the bundle reachable from the host? ==="
curl -s -o /dev/null -w "  :8903  %{http_code}  %{size_download} bytes\n" http://127.0.0.1:8903/current.tar.gz

GW=$(docker network inspect bridge --format "{{(index .IPAM.Config 0).Gateway}}")
echo "  bridge gateway: $GW"
curl -s -o /dev/null -w "  via gateway %{http_code} %{size_download} bytes\n" \
  "http://$GW:8903/current.tar.gz" || echo "  gateway fetch failed"

echo
echo "=== start a candidate the way the switch will ==="
docker rm -f b3d-rehearse >/dev/null 2>&1
docker run -d --name b3d-rehearse -p 8198:8100 \
  -v /opt/b3d/container-agents:/var/lib/b3d \
  -v /opt/b3d/tls:/etc/nginx/b3d-tls \
  -e B3D_HOST=192.168.100.211 \
  -e B3D_SITE_URL="http://$GW:8903/current.tar.gz" \
  ghcr.io/kumakaiha/b3d-studio-cloud:latest >/dev/null

for i in $(seq 1 120); do
  c=$(curl -sk -o /dev/null -w "%{http_code}" https://127.0.0.1:8198/healthz 2>/dev/null || echo 000)
  if [ "$c" = "200" ]; then echo "  healthz 200 after ${i}s"; break; fi
  sleep 1
done

echo
echo "=== did it fetch, and what does it serve? ==="
docker logs b3d-rehearse 2>&1 | grep -E "fetching|unpacked|FATAL|refusing" | head -4
for p in "" bambustudio.wasm bambu/resources/web/homepage3/home.html; do
  printf "  %-46s " "/$p"
  curl -sk -o /dev/null -w "%{http_code}\n" "https://127.0.0.1:8198/$p"
done

echo
echo "=== cleanup ==="
docker rm -f b3d-rehearse >/dev/null 2>&1 && echo "  removed"
REMOTE