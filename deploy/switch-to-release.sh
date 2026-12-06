#!/bin/bash
# Switch production from "serve a mounted /opt/b3d/www" to "fetch a bundle at
# boot" - the end state, with no host path for the site.
#
# Safety: the candidate runs on PORT+2 and must pass acceptance BEFORE the old
# container is touched. If anything fails, production is left exactly as it was.
set -u
PORT="${PORT:-8140}"
GHCR=ghcr.io/kumakaiha/b3d-studio-cloud:latest
TAR="${TAR:-/opt/b3d/bundles/current.tar.gz}"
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
bash /opt/bundle-server.sh start >/dev/null 2>&1 || fail "cannot start the bundle server" 2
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
docker rename b3d-next b3d-cloud || { docker rename b3d-old b3d-cloud; fail "cannot promote the candidate"; }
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