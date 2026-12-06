#!/bin/bash
# Rehearse the switch's candidate phase WITHOUT touching production.
#
# The candidate is brought up on a spare port from the published bundle, checked
# the same way the real switch checks it, then removed. Production on 8140 is not
# touched at any point - this proves the mechanics, not the bundle's cloud support
# (which the current stock bundle legitimately fails).
set -u
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"
S=root@192.168.100.211

ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no $S "bash -s" <<'REMOTE'
set -u
CAND=8146
GHCR=ghcr.io/kumakaiha/b3d-studio-cloud:latest

echo "=== production before (must stay like this) ==="
curl -sk -o /dev/null -w "  8140 healthz=%{http_code}\n" https://127.0.0.1:8140/healthz

echo
echo "=== bundle reachable on the persistent server? ==="
curl -s -o /dev/null -w "  current.tar.gz %{http_code} %{size_download}\n" http://127.0.0.1:8903/current.tar.gz

echo
echo "=== start a candidate on :$CAND from the bundle URL ==="
docker rm -f b3d-rehearse >/dev/null 2>&1
docker run -d --name b3d-rehearse -p $CAND:8100 \
  -v /opt/b3d/container-agents:/var/lib/b3d \
  -v /opt/b3d/tls:/etc/nginx/b3d-tls \
  -e B3D_HOST=192.168.100.211 \
  -e B3D_SITE_URL=http://192.168.100.211:8903/current.tar.gz \
  "$GHCR" >/dev/null

OK=0
for i in $(seq 1 120); do
  c=$(curl -sk -o /dev/null -w "%{http_code}" "https://127.0.0.1:$CAND/healthz" 2>/dev/null || echo 000)
  w=$(curl -sk -o /dev/null -w "%{http_code}" "https://127.0.0.1:$CAND/bambustudio.wasm" 2>/dev/null || echo 000)
  [ "$c" = "200" ] && [ "$w" = "200" ] && { echo "  up after ${i}s"; OK=1; break; }
  sleep 1
done
[ "$OK" = "1" ] && echo "  candidate booted from the bundle URL" || { docker logs b3d-rehearse 2>&1 | tail -8; }

echo
echo "=== candidate must serve app + pages ==="
docker inspect b3d-rehearse --format "  mounts: {{range .Mounts}}{{.Type}}:{{.Destination}} {{end}}"
for f in "" bambustudio.wasm favicon.ico cloud-login/status \
         bambu/resources/web/homepage3/home.html \
         bambu/resources/web/device_page/dist/index.html; do
  printf "  %-48s " "/$f"; curl -sk -o /dev/null -w "%{http_code} %{size_download}\n" "https://127.0.0.1:$CAND/$f"
done
printf "  %-48s " "/nothing-xyz (want 404)"; curl -sk -o /dev/null -w "%{http_code}\n" "https://127.0.0.1:$CAND/nothing-xyz"

echo
echo "=== clean up the rehearsal ==="
docker rm -f b3d-rehearse >/dev/null 2>&1 && echo "  removed"

echo
echo "=== production after (must be unchanged) ==="
curl -sk -o /dev/null -w "  8140 healthz=%{http_code}\n" https://127.0.0.1:8140/healthz
docker ps --filter name=b3d --format "  {{.Names}} {{.Status}}"
REMOTE
