#!/bin/bash
# Switch production from "serve the mounted /opt/b3d/www" to "fetch the CI
# bundle at boot", which is the end state: no host path for the site.
#
# Keeps the old container until the new one answers, so a bad bundle cannot take
# the site down.
set -u
PORT="${PORT:-8140}"
GHCR=ghcr.io/kumakaiha/b3d-studio-cloud:latest
TAR="${TAR:-/opt/b3d/site-cache/site.tar.gz}"

echo "=== 1. acceptance on the bundle ==="
bash /opt/accept-release.sh "$TAR" || { echo "REFUSING: bundle not ready"; exit 2; }

echo
echo "=== 2. serve the bundle for the container to fetch ==="
pkill -f 'http.server 8903' 2>/dev/null
cd /opt/b3d/site-cache && nohup python3 -m http.server 8903 --bind 0.0.0.0 >/tmp/site-srv.log 2>&1 &
sleep 2
curl -s -o /dev/null -w '  served=%{http_code} bytes=%{size_download}\n' http://192.168.100.211:8903/site.tar.gz

echo
echo "=== 3. start the new container alongside (port 8142) ==="
docker rm -f b3d-next >/dev/null 2>&1
docker run -d --name b3d-next -p 8142:8100 \
  -v /opt/b3d/container-agents:/var/lib/b3d \
  -v /opt/b3d/tls:/etc/nginx/b3d-tls \
  -e B3D_HOST=192.168.100.211 \
  -e B3D_SITE_URL=http://192.168.100.211:8903/site.tar.gz \
  "$GHCR" >/dev/null

echo "  waiting for it to fetch and boot..."
OK=0
for i in $(seq 1 150); do
  c=$(curl -sk -o /dev/null -w '%{http_code}' https://127.0.0.1:8142/healthz 2>/dev/null || echo 000)
  w=$(curl -sk -o /dev/null -w '%{http_code}' https://127.0.0.1:8142/bambustudio.wasm 2>/dev/null || echo 000)
  [ "$c" = "200" ] && [ "$w" = "200" ] && { echo "  up after ${i}s"; OK=1; break; }
  sleep 1
done

if [ "$OK" != "1" ]; then
  echo "  FAILED to come up; leaving production untouched"
  docker logs b3d-next 2>&1 | head -12
  docker rm -f b3d-next >/dev/null
  exit 3
fi

echo
echo "=== 4. verify it has no site mount and serves the bundle ==="
docker inspect b3d-next --format '  mounts: {{range .Mounts}}{{.Type}}:{{.Destination}} {{end}}'
for f in bambustudio.wasm bambustudio.js b3d-login-bridge.js; do
  curl -sk -o /dev/null -w "  $f %{http_code} %{size_download}\n" "https://127.0.0.1:8142/$f"
done

echo
echo "=== 5. swap ==="
docker rm -f b3d-cloud >/dev/null 2>&1
docker rename b3d-next b3d-cloud
docker rm -f b3d-cloud >/dev/null 2>&1 || true
# recreate under the final name with the final ports
docker run -d --name b3d-cloud --restart unless-stopped \
  -p $PORT:8100 -p $((PORT+1)):8101 \
  -v /opt/b3d/container-agents:/var/lib/b3d \
  -v /opt/b3d/tls:/etc/nginx/b3d-tls \
  -e B3D_HOST=192.168.100.211 \
  -e B3D_SITE_URL=http://192.168.100.211:8903/site.tar.gz \
  "$GHCR" >/dev/null
docker rm -f b3d-next >/dev/null 2>&1

for i in $(seq 1 150); do
  c=$(curl -sk -o /dev/null -w '%{http_code}' https://127.0.0.1:$PORT/healthz 2>/dev/null || echo 000)
  [ "$c" = "200" ] && { echo "  final container healthy after ${i}s"; break; }
  sleep 1
done

echo
echo "=== final state ==="
docker ps --filter name=b3d-cloud --format '  {{.Names}} {{.Image}} {{.Status}}'
docker inspect b3d-cloud --format '  mounts: {{range .Mounts}}{{.Type}}:{{.Destination}} {{end}}'
for p in / /bambustudio.wasm /cloud-login/status; do
  curl -sk -o /dev/null -w "  $p %{http_code}\n" "https://192.168.100.211:$PORT$p"
done
