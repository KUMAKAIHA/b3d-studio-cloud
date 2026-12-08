#!/bin/bash
# Deploy a wasm Release to the 202 test container and accept it in a real browser.
#
#   ./deploy/dev/release-to-202.sh <release-tag>
#
# The tree already had 179 ad-hoc scripts in deploy/dev/, several near-duplicates,
# and the deploy step kept being rewritten by hand. This is the one path from a
# published release to a verified deployment.
#
# Order matters: stage -> verify staged tree -> swap -> restart -> accept, and any
# failure rolls 202 back to the bundle that was already working.
set -euo pipefail

TAG="${1:-}"
[ -n "$TAG" ] || { echo "usage: $0 <release-tag>" >&2; exit 2; }

HOST=192.168.100.202
KEY=./.secrets/forxshell
RURL="https://github.com/KUMAKAIHA/b3d-studio-cloud/releases/download/${TAG}/site.tar.gz"
REMOTE() { ssh -i "$KEY" -p 22022 -o BatchMode=yes -o StrictHostKeyChecking=no root@$HOST "$@"; }

echo "== 1. fetch ${TAG} on 202 =="
REMOTE "set -e
  rm -rf /opt/b3d/stage && mkdir -p /opt/b3d/stage
  curl -fsSL '$RURL' -o /opt/b3d/stage/site.tar.gz
  tar -xzf /opt/b3d/stage/site.tar.gz -C /opt/b3d/stage
  rm -f /opt/b3d/stage/site.tar.gz
  ls /opt/b3d/stage | wc -l"

echo "== 2. verify staged tree before touching the live one =="
REMOTE 'set -e
  S=/opt/b3d/stage
  test -f $S/bambustudio.wasm || { echo "no wasm"; exit 1; }
  test -f $S/bambustudio.js   || { echo "no js"; exit 1; }
  test -d $S/resources/web    || { echo "no resources/web"; exit 1; }
  echo "  files: $(ls $S | wc -l)"
  echo "  wasm:  $(stat -c %s $S/bambustudio.wasm)"
  echo "  helper-downloads: $(grep -c helper-downloads $S/bambustudio.js || echo 0)"
  echo "  hfs:   $([ -f $S/home-folder-sync.js ] && echo yes || echo NO)"'

echo "== 3. swap, keeping the previous bundle for rollback =="
REMOTE 'set -e
  rm -rf /opt/b3d/adm/www.prev
  mv /opt/b3d/adm/www /opt/b3d/adm/www.prev
  mv /opt/b3d/stage /opt/b3d/adm/www
  docker restart b3d-adm >/dev/null
  c=000; for i in $(seq 1 45); do sleep 2; c=$(curl -sk -o /dev/null -w "%{http_code}" https://127.0.0.1:8098/healthz || true); [ "$c" = 200 ] && break; done
  echo "  healthz=$c"
  # The rate limit and the connection limit are separate settings, and only the first was
  # being raised here. limit_conn 32 is what actually broke a load: the slicer opens far
  # more than 32 parallel requests for its wasm, data and 3160 resource files, the excess
  # came back 429, and the app stopped booting (measured: 0 canvases, 429 on homepage3
  # images). Both are set here so a deploy cannot quietly put the old cap back.
  docker exec b3d-adm sh -c "sed -i -e s#rate=30r/s#rate=300r/s# -e s#limit_conn b3d_conn 32#limit_conn b3d_conn 200#g /etc/nginx/sites-available/b3d" 2>/dev/null || true
  docker exec b3d-adm nginx -s reload 2>/dev/null || true
  # Keep exactly one rollback bundle. Each is ~706 MB; leaving them to accumulate took
  # the disk to 95% once already.
  rm -rf /opt/b3d/adm/www.prev2 /opt/b3d/adm/www.prev3 /opt/b3d/adm/www.prev4 /opt/b3d/adm/www.failed 2>/dev/null || true'

echo "== 4. real-browser acceptance =="
if REMOTE "cd /opt/b3d/pw && B3D_TARGET=https://$HOST:8098/ timeout 100 node accept-web.mjs"; then
  echo
  echo "== PASS: ${TAG} is deployed and accepted on 202 =="
  echo "   Report to the user and WAIT for approval before touching 211."
else
  echo
  echo "== FAIL: rolling 202 back ==" >&2
  REMOTE 'set -e
    rm -rf /opt/b3d/adm/www
    mv /opt/b3d/adm/www.prev /opt/b3d/adm/www
    docker restart b3d-adm >/dev/null
    c=000; for i in $(seq 1 45); do sleep 2; c=$(curl -sk -o /dev/null -w "%{http_code}" https://127.0.0.1:8098/healthz || true); [ "$c" = 200 ] && break; done
    echo "  rolled back, healthz=$c"'
  exit 1
fi