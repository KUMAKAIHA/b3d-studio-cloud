#!/bin/bash
# Put the image into service and verify from OUTSIDE the container.
set -u
NAME=b3d-cloud
PORT="${PORT:-8140}"

# Which image to run. This used to be the hardcoded local tag b3d-studio-cloud:test, which had
# drifted from reality in three directions at once: the container on 211 runs 'b3d-cloud-new',
# the local image there is b3d-cloud-new:latest, and the images this repo publishes live at
# ghcr.io/kumakaiha/b3d-studio-cloud. Nothing connected those names, which is why 211 sat two
# days behind - upgrading it required knowing all three by hand.
#
# Pass an explicit reference to upgrade:
#     ./run-container-211.sh ghcr.io/kumakaiha/b3d-studio-cloud:latest
# With no argument it reuses whatever image the container is already on, so a plain re-run does
# not silently change versions.
IMAGE="${1:-}"
if [ -z "$IMAGE" ]; then
  IMAGE=$(docker inspect "$NAME" --format '{{.Config.Image}}' 2>/dev/null || true)
  [ -n "$IMAGE" ] || { echo "no image given and no existing $NAME to read it from" >&2; exit 2; }
  echo "reusing current image: $IMAGE"
else
  echo "requested image: $IMAGE"
  # Pull only when the reference looks remote, so a local tag still works offline.
  case "$IMAGE" in
    */*|*:*) case "$IMAGE" in localhost/*) ;; *) docker pull "$IMAGE" || exit 1 ;; esac ;;
  esac
fi

# Keep the previous container's image name so a bad upgrade can be reverted by re-running with
# the old reference. The data volume is untouched either way - only the image changes.
PREV_IMAGE=$(docker inspect "$NAME" --format '{{.Config.Image}}' 2>/dev/null || true)
[ -n "$PREV_IMAGE" ] && echo "previous image (for rollback): $PREV_IMAGE"

# The site files come from a Docker volume at /opt/b3d/www, NOT from the image. Measured on 211:
# the volume held a 64,009,438-byte wasm from 2026-12-07 while the image had moved on twice. That
# is the mechanism behind "211 never updates": replacing the image changes nothing the browser
# loads, because the mount shadows it.
#
# So an upgrade has two parts and this script only does the second. Before running it, refresh the
# volume from a release:
#
#     TAG=wasm-YYYYMMDD-HHMMSS-<sha>
#     VOL=$(docker inspect b3d-cloud --format '{{range .Mounts}}{{if eq .Destination "/opt/b3d/www"}}{{.Name}}{{end}}{{end}}')
#     docker run --rm -v "$VOL":/dst -v "$PWD":/src alpine \
#       sh -c "rm -rf /dst/* && cp -a /src/site/. /dst/"
#
# The script warns when the volume looks older than the image rather than pretending it is done.
WWW_VOL=$(docker inspect "$NAME" --format '{{range .Mounts}}{{if eq .Destination "/opt/b3d/www"}}{{if .Name}}{{.Name}}{{else}}{{.Source}}{{end}}{{end}}{{end}}' 2>/dev/null)
if [ -n "$WWW_VOL" ]; then
  VOL_WASM=$(docker run --rm -v "$WWW_VOL":/w alpine stat -c %s /w/bambustudio.wasm 2>/dev/null || echo 0)
  IMG_WASM=$(docker run --rm --entrypoint sh "$IMAGE" -c 'stat -c %s /opt/b3d/www/bambustudio.wasm 2>/dev/null || echo 0' 2>/dev/null || echo 0)
  echo "site volume wasm: ${VOL_WASM:-0} bytes   image wasm: ${IMG_WASM:-0} bytes"
  if [ "${VOL_WASM:-0}" != "0" ] && [ "${VOL_WASM:-0}" != "${IMG_WASM:-0}" ]; then
    echo "NOTE: the volume shadows the image, so the browser will keep loading the volume's bundle."
    echo "      Refresh it from a release first (see the comment above) if you meant to upgrade."
  fi
fi

docker rm -f $NAME b3dtest >/dev/null 2>&1
mkdir -p /opt/b3d/container-agents

docker run -d --name $NAME --restart unless-stopped \
  -p $PORT:8100 -p $((PORT+1)):8101 \
  -v /opt/b3d/www:/opt/b3d/www \
  -v /opt/b3d/container-agents:/var/lib/b3d \
  -e B3D_HOST=192.168.100.211 \
  "$IMAGE" >/dev/null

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
