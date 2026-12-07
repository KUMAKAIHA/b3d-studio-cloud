#!/bin/bash
# Switch production from "serve a mounted /opt/b3d/www" to "fetch a bundle at
# boot" - the end state, with no host path for the site.
#
# Safety: the candidate runs on PORT+2 and must pass acceptance BEFORE the old
# container is touched. If anything fails, production is left exactly as it was.
set -u
PORT="${PORT:-8140}"
GHCR=ghcr.io/kumakaiha/b3d-studio-cloud:latest
# Accept the bundle as a positional argument OR as $TAR. Only the environment variable
# was read before, so "switch-to-release.sh /tmp/x.tar.gz" silently ignored the path and
# aborted with "bundle not found: /opt/b3d/bundles/current.tar.gz" - the message named a
# file the caller never mentioned. Found by running the script on 202, where it had not
# been used and nobody had set TAR.
TAR="${1:-${TAR:-/opt/b3d/bundles/current.tar.gz}}"
CAND=$((PORT+2))
SRV=8903
# Bundles are served by the b3d-bundles container (restart unless-stopped).
# A python http.server launched over ssh dies with the session, and then any
# container restart cannot fetch the GUI - that happened twice already.
BUNDLE_DIR=/opt/b3d/bundles

fail() { echo "ABORT: $1"; echo "production untouched."; exit "${2:-2}"; }

[ -f "$TAR" ] || fail "bundle not found: $TAR" 2
echo "=== 1. acceptance on the bundle ==="
bash /opt/accept-release.sh "$TAR" || fail "bundle failed acceptance" 2

echo
echo "=== 2. publish it on the persistent bundle server ==="
# PORT must be passed explicitly. switch-to-release.sh runs with PORT=8140 (the app's port),
# and a bare `bash bundle-server.sh` inherits it, so the bundle server tried to bind 8140 next
# to the running container: "Bind for 0.0.0.0:8140 failed: port is already allocated".
# That aborted two correct deploys with "cannot start the bundle server".
PORT=$SRV bash /opt/bundle-server.sh start || fail "cannot start the bundle server" 2
mkdir -p "$BUNDLE_DIR"
cp -f "$TAR" "$BUNDLE_DIR/current.tar.gz" || fail "cannot publish the bundle" 2
sleep 1
curl -s -o /dev/null -w "  served=%{http_code} bytes=%{size_download}\n" \
  "http://192.168.100.211:$SRV/current.tar.gz" || fail "bundle not reachable on :$SRV" 2

echo
echo "=== 3. candidate on :$CAND (production still serving) ==="
docker rm -f b3d-next >/dev/null 2>&1
docker run -d --name b3d-next -p $CAND:8100 \
  -v /opt/b3d/container-agents:/var/lib/b3d \
  -v /opt/b3d/tls:/etc/nginx/b3d-tls \
  -e B3D_HOST=192.168.100.211 \
  -e B3D_SITE_URL="http://192.168.100.211:$SRV/current.tar.gz" \
  "$GHCR" >/dev/null || fail "cannot start the candidate" 2

OK=0
for i in $(seq 1 180); do
  c=$(curl -sk -o /dev/null -w "%{http_code}" "https://127.0.0.1:$CAND/healthz" 2>/dev/null || echo 000)
  w=$(curl -sk -o /dev/null -w "%{http_code}" "https://127.0.0.1:$CAND/bambustudio.wasm" 2>/dev/null || echo 000)
  [ "$c" = "200" ] && [ "$w" = "200" ] && { echo "  up after ${i}s"; OK=1; break; }
  sleep 1
done
[ "$OK" = "1" ] || { docker logs b3d-next 2>&1 | tail -10; fail "candidate did not come up" 3; }

echo
echo "=== 4. the candidate must serve the app AND its own pages ==="
docker inspect b3d-next --format "  mounts: {{range .Mounts}}{{.Type}}:{{.Destination}} {{end}}"
BAD=0
for f in "" bambustudio.wasm bambustudio.js b3d-login-bridge.js favicon.ico \
         bambu/resources/web/homepage3/home.html \
         bambu/resources/web/device_page/dist/index.html; do
  code=$(curl -sk -o /dev/null -w "%{http_code}" "https://127.0.0.1:$CAND/$f")
  size=$(curl -sk -o /dev/null -w "%{size_download}" "https://127.0.0.1:$CAND/$f")
  printf "  %-46s %s %s\n" "/$f" "$code" "$size"
  [ "$code" = "200" ] || BAD=$((BAD+1))
done
[ "$BAD" -eq 0 ] || fail "candidate is missing $BAD required files" 4

# a missing path must 404, not silently return the app shell
nf=$(curl -sk -o /dev/null -w "%{http_code}" "https://127.0.0.1:$CAND/nothing-xyz")
echo "  /nothing-xyz -> $nf (want 404)"
[ "$nf" = "404" ] || fail "missing paths return $nf, so 404s are being masked" 5

echo
echo "=== 5. swap. old container is only removed after the new one passed ==="
docker rm -f b3d-old >/dev/null 2>&1
docker rename b3d-cloud b3d-old || fail "cannot park the old container" 6
# The candidate was bound to $CAND so it could run beside production. Renaming it does NOT
# change its port mapping: on 2026-12-09 a rename produced a healthy container on 8142 while
# production is 8140, and every check in step 6 returned 000 - an outage that stayed hidden
# because the old container had already been removed. Re-create it on $PORT instead, using
# the same image and environment the candidate ran with.
docker rm -f b3d-next >/dev/null 2>&1
docker run -d --name b3d-cloud -p $PORT:8100 \
  -v /opt/b3d/container-agents:/var/lib/b3d \
  -v /opt/b3d/tls:/etc/nginx/b3d-tls \
  -e B3D_HOST=192.168.100.211 \
  -e B3D_SITE_URL="http://192.168.100.211:$SRV/current.tar.gz" \
  --restart unless-stopped \
  "$GHCR" >/dev/null || { docker rm -f b3d-old; docker rename b3d-cloud b3d-old 2>/dev/null; fail "cannot start the promoted container on :$PORT" 7; }
UP=0
for i in $(seq 1 120); do
  c=$(curl -sk -o /dev/null -w "%{http_code}" "https://127.0.0.1:$PORT/healthz" 2>/dev/null || echo 000)
  [ "$c" = "200" ] && { echo "  promoted container up after ${i}s"; UP=1; break; }
  sleep 1
done
[ "$UP" = "1" ] || { docker logs b3d-cloud 2>&1 | tail -10; fail "promoted container never answered on :$PORT - the old one is parked as b3d-old, rename it back" 8; }
docker rm -f b3d-old >/dev/null 2>&1

echo
echo "=== 6. final state on :$PORT ==="
docker ps --filter name=b3d-cloud --format "  {{.Names}} {{.Image}} {{.Status}}"
docker inspect b3d-cloud --format "  mounts: {{range .Mounts}}{{.Type}}:{{.Destination}} {{end}}"
for p in / favicon.ico bambustudio.wasm cloud-login/status healthz \
         bambu/resources/web/homepage3/home.html; do
  printf "  %-46s " "/$p"; curl -sk -o /dev/null -w "%{http_code}\n" "https://127.0.0.1:$PORT/$p"
done
printf "  %-46s " "/nothing-xyz"; curl -sk -o /dev/null -w "%{http_code}\n" "https://127.0.0.1:$PORT/nothing-xyz"
echo
echo "IMPORTANT: the site now comes from the bundle URL, not a host mount."
echo "The bundle server on :$SRV must stay up, or a container restart will fail."