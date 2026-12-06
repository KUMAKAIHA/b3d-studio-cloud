#!/bin/bash
# The pre-flight exists to stop a bad image from replacing a working one. Verify it:
#   1. with the current good image it must PASS
#   2. with a deliberately broken nginx config it must REFUSE
set -u
K="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"

ssh -i "$K" -p 22022 -o StrictHostKeyChecking=no root@192.168.100.211 "bash -s" <<'REMOTE'
set -u
T=$(cat /tmp/ghtoken)
echo "$T" | docker login ghcr.io -u KUMAKAIHA --password-stdin >/dev/null 2>&1

echo "=== 1. the current image must pass the nginx pre-flight ==="
if docker run --rm \
     -v /opt/b3d/container-agents:/var/lib/b3d \
     -v /opt/b3d/tls:/etc/nginx/b3d-tls \
     --entrypoint nginx ghcr.io/kumakaiha/b3d-studio-cloud:latest -t 2>&1 | grep -q 'test is successful'; then
  echo "  PASS: current image config is valid"
else
  echo "  FAIL: current image config reported invalid"
  docker run --rm -v /opt/b3d/tls:/etc/nginx/b3d-tls \
    --entrypoint nginx ghcr.io/kumakaiha/b3d-studio-cloud:latest -t 2>&1 | tail -3
fi

echo
echo "=== 2. a deliberately broken config must be rejected ==="
TMP=/tmp/nginx-broken.conf
cat > "$TMP" <<'BAD'
server {
    listen 8100 ssl;
    location = /healthz {
        if (!-S /run/b3d/agentd.sock) { return 503; }
    }
}
BAD
docker run --rm -v "$TMP":/etc/nginx/sites-available/b3d:ro \
  -v /opt/b3d/tls:/etc/nginx/b3d-tls \
  --entrypoint nginx ghcr.io/kumakaiha/b3d-studio-cloud:latest -t 2>&1 | tail -3

echo
echo "=== 3. production untouched throughout ==="
docker ps --filter name=b3d-cloud --format '  {{.Names}} {{.Status}}'
curl -sk -o /dev/null -w "  healthz=%{http_code}\n" https://127.0.0.1:8140/healthz
REMOTE
