#!/bin/bash
# Container must bootstrap its GUI from a URL, using the CI image.
#
# The HTTP server has to be reachable from INSIDE the container: 127.0.0.1 in
# there is the container itself, not the host. Use the host's LAN address.
set -u
HOST_IP=192.168.100.211
PORT=8160

pkill -f 'http.server 8902' 2>/dev/null
cd /tmp && nohup python3 -m http.server 8902 --bind 0.0.0.0 >/tmp/srv.log 2>&1 &
sleep 2
curl -s -o /dev/null -w 'host serves=%{http_code}\n' "http://$HOST_IP:8902/site.tar.gz"

docker rm -f b3d-rel >/dev/null 2>&1
docker run -d --name b3d-rel -p $PORT:8100 -p $((PORT+1)):8101 \
  -e B3D_HOST=$HOST_IP \
  -e B3D_SITE_URL="http://$HOST_IP:8902/site.tar.gz" \
  ghcr.io/kumakaiha/b3d-studio-cloud:latest >/dev/null

echo "waiting for the bundle..."
for i in $(seq 1 120); do
  w=$(docker exec b3d-rel sh -c 'test -f /opt/b3d/www/bambustudio.wasm && echo 1 || echo 0' 2>/dev/null)
  c=$(curl -sk -o /dev/null -w '%{http_code}' "https://127.0.0.1:$PORT/healthz" 2>/dev/null || echo 000)
  [ "$w" = "1" ] && [ "$c" = "200" ] && { echo "ready after ${i}s"; break; }
  sleep 1
done

echo "=== probes (no bind mount) ==="
for spec in "/:index" "/bambustudio.wasm:wasm" "/cloud-login/status:login"; do
  path="${spec%%:*}"; label="${spec##*:}"
  code=$(curl -sk -o /dev/null -w '%{http_code}' "https://127.0.0.1:$PORT$path")
  size=$(curl -sk -o /dev/null -w '%{size_download}' "https://127.0.0.1:$PORT$path")
  echo "  $label $code size=$size"
done

echo "=== login bridge injected at boot ==="
curl -sk "https://127.0.0.1:$PORT/" | grep -o 'b3d-login-bridge[^>]*' | head -1

echo "=== entrypoint ==="
docker logs b3d-rel 2>&1 | head -12
