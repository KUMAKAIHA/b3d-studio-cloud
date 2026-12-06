#!/bin/bash
# Deploy the image with NO bind mount: the GUI comes from a Release asset, which
# is the point of the whole pipeline. Falls back to the existing local bundle if
# no release is given.
set -u
NAME=b3d-cloud
PORT="${PORT:-8140}"
GHCR=ghcr.io/kumakaiha/b3d-studio-cloud:latest
SITE_URL="${SITE_URL:-}"

echo "=== pull ==="
T=$(cat /tmp/ghtoken 2>/dev/null)
[ -n "$T" ] && echo "$T" | docker login ghcr.io -u KUMAKAIHA --password-stdin >/dev/null 2>&1
docker pull "$GHCR" 2>&1 | tail -2

docker rm -f $NAME >/dev/null 2>&1
mkdir -p /opt/b3d/container-agents /opt/b3d/tls

ARGS="-p $PORT:8100 -p $((PORT+1)):8101
  -v /opt/b3d/container-agents:/var/lib/b3d
  -v /opt/b3d/tls:/etc/nginx/b3d-tls
  -e B3D_HOST=192.168.100.211"
if [ -n "$SITE_URL" ]; then
  ARGS="$ARGS -e B3D_SITE_URL=$SITE_URL"
  echo "  site: $SITE_URL"
else
  ARGS="$ARGS -v /opt/b3d/www:/opt/b3d/www"
  echo "  site: mounted /opt/b3d/www (no release yet)"
fi

docker run -d --name $NAME --restart unless-stopped $ARGS "$GHCR" >/dev/null

for i in $(seq 1 60); do
  c=$(curl -sk -o /dev/null -w '%{http_code}' "https://127.0.0.1:$PORT/healthz" 2>/dev/null || echo 000)
  [ "$c" = "200" ] && { echo "up after ${i}s"; break; }
  sleep 1
done

echo "=== probes ==="
for p in healthz:healthz "" :index bambustudio.wasm:wasm cloud-login/status:login; do
  path="${p%%:*}"; label="${p##*:}"
  [ -z "$path" ] && path=""
  code=$(curl -sk -o /dev/null -w '%{http_code}' "https://127.0.0.1:$PORT/$path" 2>/dev/null)
  echo "  $label $code"
done

echo "=== mount check (must show no /opt/b3d/www bind when SITE_URL is set) ==="
docker inspect $NAME --format '{{json .Mounts}}' 2>/dev/null
echo
docker logs $NAME 2>&1 | head -12
