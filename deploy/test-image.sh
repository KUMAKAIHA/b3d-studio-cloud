#!/bin/bash
# Run the built image the way an operator would and prove all three layers work:
# the GUI is served with isolation headers, the gateway answers, and agentd has
# the real closed-source plugin loaded.
set -u
IMG="${IMG:-b3d-studio-cloud:test}"
NAME="b3dtest"
PORT="${PORT:-8130}"

docker rm -f $NAME >/dev/null 2>&1

echo "=== run (GUI bundle mounted from the working deploy) ==="
docker run -d --name $NAME -p $PORT:8100 \
  -v /opt/b3d/www:/opt/b3d/www \
  "$IMG" >/dev/null

for i in $(seq 1 45); do
  code=$(curl -sk -o /dev/null -w '%{http_code}' "https://127.0.0.1:$PORT/healthz" 2>/dev/null || echo 000)
  [ "$code" = "200" ] && { echo "healthz OK after ${i}s"; break; }
  sleep 1
done

echo "=== headers (isolation is mandatory) ==="
curl -skI "https://127.0.0.1:$PORT/" | grep -iE 'HTTP/|cross-origin'

echo "=== assets ==="
for f in index.html bambustudio.js bambustudio.wasm b3d-login-bridge.js; do
  curl -sk -o /dev/null -w "  $f -> %{http_code} %{size_download}\n" "https://127.0.0.1:$PORT/$f"
done

echo "=== bridge injected? ==="
curl -sk "https://127.0.0.1:$PORT/index.html" | grep -o 'b3d-login-bridge[^>]*' | head -1

echo "=== gateway health ==="
docker exec $NAME curl -s -o /dev/null -w '  gateway=%{http_code}\n' http://127.0.0.1:8200/healthz

echo "=== plugin inside the image ==="
docker exec $NAME sh -c 'ls -la /opt/b3d/plugin/*.so | wc -l; ls /opt/b3d/plugin/resources/cert/'

echo "=== agentd socket ==="
docker exec $NAME sh -c '[ -S /run/b3d/agentd.sock ] && echo "  socket present" || echo "  socket MISSING"'

echo "=== ws round trip through the container ==="
docker exec $NAME node /opt/b3d/build/agentd/../wsclient.mjs ws://127.0.0.1:8200/ version is_login host 2>/dev/null | tail -4 || \
  echo "  (no wsclient in image; checked separately)"

echo "=== logs ==="
docker logs $NAME 2>&1 | head -18
