#!/bin/bash
# Put the image into service and verify from OUTSIDE the container.
set -u
NAME=b3d-cloud
PORT="${PORT:-8140}"
docker rm -f $NAME b3dtest >/dev/null 2>&1
mkdir -p /opt/b3d/container-agents

docker run -d --name $NAME --restart unless-stopped \
  -p $PORT:8100 -p $((PORT+1)):8101 \
  -v /opt/b3d/www:/opt/b3d/www \
  -v /opt/b3d/container-agents:/var/lib/b3d \
  -e B3D_HOST=192.168.100.211 \
  b3d-studio-cloud:test >/dev/null

for i in $(seq 1 45); do
  c=$(curl -sk -o /dev/null -w '%{http_code}' "https://127.0.0.1:$PORT/healthz" 2>/dev/null || echo 000)
  [ "$c" = "200" ] && { echo "up after ${i}s"; break; }
  sleep 1
done

echo "=== container ==="
docker ps --filter name=$NAME --format '{{.Names}} | {{.Status}} | {{.Ports}}'

echo "=== probes from outside ==="
curl -sk -o /dev/null -w '  healthz     %{http_code}\n' "https://192.168.100.211:$PORT/healthz"
curl -sk -o /dev/null -w '  index       %{http_code} %{size_download}\n' "https://192.168.100.211:$PORT/"
curl -sk -o /dev/null -w '  wasm        %{http_code} %{size_download}\n' "https://192.168.100.211:$PORT/bambustudio.wasm"
curl -sk -o /dev/null -w '  bridge      %{http_code}\n' "https://192.168.100.211:$PORT/b3d-login-bridge.js"
curl -s  -o /dev/null -w '  http redir  %{http_code}\n' "http://192.168.100.211:$((PORT+1))/" || true

echo "=== isolation headers ==="
curl -skI "https://192.168.100.211:$PORT/" | grep -i cross-origin | head -3

echo "=== inside ==="
docker exec $NAME sh -c 'echo "  plugins: $(ls /opt/b3d/plugin/*.so | wc -l)"; [ -S /run/b3d/agentd.sock ] && echo "  agentd socket ok"'
docker exec $NAME curl -s -o /dev/null -w '  gateway %{http_code}\n' http://127.0.0.1:8200/healthz

echo "=== logs ==="
docker logs $NAME 2>&1 | head -14
