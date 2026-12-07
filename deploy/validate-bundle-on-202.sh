#!/bin/bash
# Validate a bundle on 202 - never on 211. 211 is deployment only.
#
#   validate-bundle-on-202.sh <tarball> [port]
#
# Runs the image with the bundle, then checks what a browser would need. It cannot
# render the GUI (no headless chrome on 202 yet), so it verifies the plumbing the
# blank-page bug turned out to depend on, and reports the rest as NOT CHECKED.
set -u
TAR="${1:?usage: validate-bundle-on-202.sh <site.tar.gz> [port]}"
PORT="${2:-8090}"
IMG=ghcr.io/kumakaiha/b3d-studio-cloud:latest
NAME=b3d-verify

echo "=== 1. acceptance on the tarball itself ==="
bash /opt/accept-release.sh "$TAR" 2>&1 | tail -6
RC=${PIPESTATUS[0]}
[ "$RC" = "0" ] || { echo "  acceptance failed, stopping"; exit "$RC"; }

echo
echo "=== 2. serve it on :$PORT ==="
docker rm -f "$NAME" >/dev/null 2>&1
mkdir -p /opt/b3d/verify/www /opt/b3d/verify/agents /opt/b3d/verify/tls
tar -xzf "$TAR" -C /opt/b3d/verify/www
[ -f /opt/b3d/verify/www/bambustudio.html ] && mv -f /opt/b3d/verify/www/bambustudio.html /opt/b3d/verify/www/index.html
docker run -d --name "$NAME" -p "$PORT:8100" \
  -v /opt/b3d/verify/www:/opt/b3d/www:ro \
  -v /opt/b3d/verify/agents:/var/lib/b3d \
  -v /opt/b3d/verify/tls:/etc/nginx/b3d-tls \
  -e B3D_HOST=192.168.100.202 \
  "$IMG" >/dev/null || { echo "  cannot start the container"; exit 1; }
for i in $(seq 1 90); do
  c=$(curl -sk -m 5 -o /dev/null -w "%{http_code}" "https://127.0.0.1:$PORT/healthz" 2>/dev/null)
  [ "$c" = "200" ] && { echo "  healthz 200 after ${i}s"; break; }
  sleep 1
done

echo
echo "=== 3. every file the runtime needs ==="
BAD=0
for f in "" bambustudio.wasm bambustudio.js bambustudio.data index.html \
         t-isolation.html t-worker.js favicon.ico \
         bambu/resources/web/homepage3/home.html; do
  code=$(curl -sk -m 120 -o /dev/null -w "%{http_code}" "https://127.0.0.1:$PORT/$f")
  size=$(curl -sk -m 120 -o /dev/null -w "%{size_download}" "https://127.0.0.1:$PORT/$f")
  printf "  %-46s %s %s\n" "/$f" "$code" "$size"
  [ "$code" = "200" ] || BAD=$((BAD+1))
done

echo
echo "=== 4. the trap from milestone 157: an export nothing calls ==="
NICK=$(docker exec "$NAME" sh -c "strings /opt/b3d/www/bambustudio.wasm | grep -c bambu_network_get_user_nickname" 2>/dev/null || echo 0)
if [ "$NICK" = "0" ]; then echo "  PASS  get_user_nickname absent";
else echo "  FAIL  get_user_nickname present ($NICK) - this export blanks the GUI"; BAD=$((BAD+1)); fi

echo
echo "=== 5. is the stub still complete? ==="
SYMS=$(docker exec "$NAME" sh -c "strings /opt/b3d/www/bambustudio.wasm | grep -oE \"bambu_network_[a-z0-9_]+\" | sort -u | wc -l" 2>/dev/null || echo 0)
echo "  distinct bambu_network_ symbols: $SYMS"
[ "$SYMS" -ge 55 ] || { echo "  FAIL  too few"; BAD=$((BAD+1)); }

echo
if [ "$BAD" = "0" ]; then echo "RESULT: PASS on 202 (GUI rendering itself NOT verified here)";
else echo "RESULT: FAIL ($BAD problems)"; fi
echo "  container left running as $NAME on :$PORT for inspection"
echo "  stop it with: docker rm -f $NAME"
exit "$BAD"