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

mkdir -p /opt/b3d/container-agents /opt/b3d/tls

# ── pre-flight ───────────────────────────────────────────────────────────────
# An invalid nginx directive once made the container crash-loop and took the site down,
# because this script deleted the old container before finding out the new image could
# not start. Validate the new image FIRST, with the same mounts it will really have
# (a bare "docker run" without the tls mount reports a missing certificate and tells
# you nothing about whether the config itself is valid).
PRE=$(docker ps --filter "name=$NAME" --filter "status=running" --format '{{.Image}}')
echo "=== pre-flight: nginx config with the real mounts ==="
if docker run --rm \
     -v /opt/b3d/container-agents:/var/lib/b3d \
     -v /opt/b3d/tls:/etc/nginx/b3d-tls \
     --entrypoint nginx "$GHCR" -t 2>&1 | grep -q 'test is successful'; then
  echo "  nginx config OK"
else
  echo "  nginx config FAILED - refusing to replace a working deployment"
  docker run --rm -v /opt/b3d/container-agents:/var/lib/b3d \
    -v /opt/b3d/tls:/etc/nginx/b3d-tls --entrypoint nginx "$GHCR" -t 2>&1 | tail -4
  [ -n "$PRE" ] && echo "  production left on: ${PRE:0:19}" || echo "  (nothing was running)"
  exit 5
fi

echo "=== pre-flight: can it boot and answer? ==="
docker rm -f b3d-preflight >/dev/null 2>&1
docker run -d --name b3d-preflight -p 8199:8100 \
  -v /opt/b3d/container-agents:/var/lib/b3d \
  -v /opt/b3d/tls:/etc/nginx/b3d-tls \
  -v /opt/b3d/www:/opt/b3d/www \
  -e B3D_HOST=192.168.100.211 "$GHCR" >/dev/null
PF=0
for i in $(seq 1 60); do
  c=$(curl -sk -o /dev/null -w '%{http_code}' https://127.0.0.1:8199/healthz 2>/dev/null || echo 000)
  [ "$c" = "200" ] && { PF=1; echo "  boots and answers after ${i}s"; break; }
  sleep 1
done
PFLOG=$(docker logs b3d-preflight 2>&1 | grep -cE 'emerg|invalid|cannot load')
docker rm -f b3d-preflight >/dev/null 2>&1
if [ "$PF" != "1" ] || [ "$PFLOG" != "0" ]; then
  echo "  pre-flight boot FAILED (nginx errors: $PFLOG)"
  [ -n "$PRE" ] && echo "  production left on: ${PRE:0:19}" || echo "  (nothing was running)"
  exit 6
fi
echo "  pre-flight passed"

docker rm -f $NAME >/dev/null 2>&1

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

# Each deploy leaves the previous image behind; thirteen of them once took this host
# to 81% disk. Keep the running image plus one rollback, drop the rest. Doing it here
# means every deploy cleans up after itself instead of needing a manual pass.
RUNNING=$(docker inspect "$NAME" --format '{{.Image}}' 2>/dev/null | cut -c1-19)
docker images --format '{{.ID}} {{.CreatedAt}}' ghcr.io/kumakaiha/b3d-studio-cloud 2>/dev/null \
  | sort -k2 -r | awk 'NR>2 {print $1}' | while read -r id; do
      [ "${id:0:19}" = "$RUNNING" ] && continue
      docker rmi -f "$id" >/dev/null 2>&1 || true
    done
docker volume prune -f >/dev/null 2>&1 || true

echo "=== mount check (must show no /opt/b3d/www bind when SITE_URL is set) ==="
docker inspect $NAME --format '{{json .Mounts}}' 2>/dev/null
echo
docker logs $NAME 2>&1 | head -12
