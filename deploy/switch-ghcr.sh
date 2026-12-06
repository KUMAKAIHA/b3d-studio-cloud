#!/bin/bash
# Replace the locally-built container with the one CI published, and verify it.
set -u
NAME=b3d-cloud
PORT=8140
GHCR=ghcr.io/kumakaiha/b3d-studio-cloud:latest

docker rm -f $NAME >/dev/null 2>&1
docker run -d --name $NAME --restart unless-stopped \
  -p $PORT:8100 -p $((PORT+1)):8101 \
  -v /opt/b3d/www:/opt/b3d/www \
  -v /opt/b3d/container-agents:/var/lib/b3d \
  -e B3D_HOST=192.168.100.211 \
  "$GHCR" >/dev/null

for i in $(seq 1 45); do
  c=$(curl -sk -o /dev/null -w '%{http_code}' "https://127.0.0.1:$PORT/healthz" 2>/dev/null || echo 000)
  [ "$c" = "200" ] && { echo "up after ${i}s"; break; }
  sleep 1
done

echo "=== running image ==="
docker ps --filter name=$NAME --format '{{.Names}} | {{.Image}} | {{.Status}}'

echo "=== probes ==="
curl -sk -o /dev/null -w '  healthz   %{http_code}\n' "https://192.168.100.211:$PORT/healthz"
curl -sk -o /dev/null -w '  index     %{http_code} %{size_download}\n' "https://192.168.100.211:$PORT/"
curl -sk -o /dev/null -w '  wasm      %{http_code} %{size_download}\n' "https://192.168.100.211:$PORT/bambustudio.wasm"
curl -sk -o /dev/null -w '  bridge    %{http_code}\n' "https://192.168.100.211:$PORT/b3d-login-bridge.js"
curl -s  -o /dev/null -w '  redir     %{http_code}\n' "http://192.168.100.211:$((PORT+1))/" || true

echo "=== isolation ==="
curl -skI "https://192.168.100.211:$PORT/" | grep -i cross-origin | head -3

echo "=== plugin + agents ==="
docker exec $NAME sh -c 'ls /opt/b3d/plugin/*.so | wc -l; [ -S /run/b3d/agentd.sock ] && echo "agentd ok"'
docker exec $NAME curl -s -o /dev/null -w '  gateway %{http_code}\n' http://127.0.0.1:8200/healthz

echo "=== logs ==="
docker logs $NAME 2>&1 | head -10
