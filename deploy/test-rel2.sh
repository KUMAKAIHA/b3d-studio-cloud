#!/bin/bash
# The container must bootstrap its GUI from a URL alone - no bind mount.
set -u
pkill -f 'http.server 8902' 2>/dev/null
cd /tmp && nohup python3 -m http.server 8902 >/tmp/srv.log 2>&1 &
sleep 2
curl -s -o /dev/null -w 'server=%{http_code}\n' http://127.0.0.1:8902/site.tar.gz

docker rm -f b3d-rel >/dev/null 2>&1
docker run -d --name b3d-rel -p 8150:8100 -p 8151:8101 \
  -e B3D_HOST=192.168.100.211 \
  -e B3D_SITE_URL=http://127.0.0.1:8902/site.tar.gz \
  b3d-rel:test >/dev/null

echo "waiting for bundle fetch..."
for i in $(seq 1 90); do
  c=$(curl -sk -o /dev/null -w '%{http_code}' https://127.0.0.1:8150/healthz 2>/dev/null || echo 000)
  w=$(docker exec b3d-rel sh -c 'ls /opt/b3d/www/bambustudio.wasm 2>/dev/null | wc -l' 2>/dev/null || echo 0)
  [ "$c" = "200" ] && [ "$w" = "1" ] && { echo "ready after ${i}s"; break; }
  sleep 1
done

echo "=== probes ==="
for spec in "/:index" "/bambustudio.wasm:wasm" "/bambustudio.js:js" "/cloud-login/status:login" "/healthz:healthz"; do
  path="${spec%%:*}"; label="${spec##*:}"
  code=$(curl -sk -o /dev/null -w '%{http_code}' "https://127.0.0.1:8150$path" 2>/dev/null)
  size=$(curl -sk -o /dev/null -w '%{size_download}' "https://127.0.0.1:8150$path" 2>/dev/null)
  echo "  $label $code size=$size"
done

echo "=== bridge injected at boot? ==="
curl -sk https://127.0.0.1:8150/ | grep -o 'b3d-login-bridge' | head -1

echo "=== entrypoint log ==="
docker logs b3d-rel 2>&1 | head -12
