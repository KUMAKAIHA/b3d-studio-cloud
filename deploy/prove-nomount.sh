#!/bin/bash
# Prove the mount-free path works today, with the CURRENT bundle, on a spare port.
# The CI bundle is not ready yet, but the delivery mechanism can be validated now:
# if this works, the only thing left when the Release lands is swapping the URL.
set -u
PORT=8144
TAR=/opt/b3d/site-cache/site.tar.gz

echo "=== 1. serve the bundle ==="
pkill -f 'http.server 8904' 2>/dev/null
mkdir -p /opt/b3d/site-serve
cp -f "$TAR" /opt/b3d/site-serve/site.tar.gz 2>/dev/null || tar -czf /opt/b3d/site-serve/site.tar.gz -C /opt/b3d/www .
ls -la /opt/b3d/site-serve/site.tar.gz
cd /opt/b3d/site-serve && nohup python3 -m http.server 8904 --bind 0.0.0.0 >/tmp/s8904.log 2>&1 &
sleep 2
curl -s -o /dev/null -w '  served=%{http_code} bytes=%{size_download}\n' http://192.168.100.211:8904/site.tar.gz

echo
echo "=== 2. run a container with NO site mount ==="
docker rm -f b3d-nomount >/dev/null 2>&1
docker run -d --name b3d-nomount -p $PORT:8100 \
  -v /opt/b3d/container-agents:/var/lib/b3d \
  -v /opt/b3d/tls:/etc/nginx/b3d-tls \
  -e B3D_HOST=192.168.100.211 \
  -e B3D_SITE_URL=http://192.168.100.211:8904/site.tar.gz \
  ghcr.io/kumakaiha/b3d-studio-cloud:latest >/dev/null

echo "  waiting for it to fetch the bundle and boot..."
OK=0
for i in $(seq 1 180); do
  c=$(curl -sk -o /dev/null -w '%{http_code}' https://127.0.0.1:$PORT/healthz 2>/dev/null || echo 000)
  w=$(curl -sk -o /dev/null -w '%{http_code}' https://127.0.0.1:$PORT/bambustudio.wasm 2>/dev/null || echo 000)
  [ "$c" = "200" ] && [ "$w" = "200" ] && { echo "  up after ${i}s"; OK=1; break; }
  sleep 1
done
[ "$OK" = "1" ] || { echo "  FAILED"; docker logs b3d-nomount 2>&1 | tail -12; exit 1; }

echo
echo "=== 3. mounts: there must be NO /opt/b3d/www bind ==="
docker inspect b3d-nomount --format '{{range .Mounts}}{{.Type}}:{{.Source}}->{{.Destination}} {{end}}'

echo
echo "=== 4. it really serves the fetched bundle ==="
for f in "" bambustudio.wasm bambustudio.js b3d-login-bridge.js; do
  curl -sk -o /dev/null -w "  /$f %{http_code} %{size_download}\n" "https://127.0.0.1:$PORT/$f"
done
echo "  bridge injected: $(curl -sk https://127.0.0.1:$PORT/ | grep -c b3d-login-bridge)"

echo
echo "=== 5. login callback works in this mode too ==="
curl -sk "https://127.0.0.1:$PORT/cloud-login/get_localhost_url"

echo
echo "=== 6. entrypoint log ==="
docker logs b3d-nomount 2>&1 | head -12
