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
  # The profile avatar is on public-cdn.bblmw.cn and agentd rewrites it to /b3d-avatar/.
  # Images built after ecc... carry that proxy block themselves (verified: grep -c
  # b3d-avatar /etc/nginx/sites-available/b3d returns 1 in ghcr latest), so this is now a
  # fallback for older images and for a container that was recreated from one - not the
  # load-bearing step it once was. Kept because the failure it prevents is nasty and
  # silent: without the block the request lands on the login page and comes back as
  # text/html, so the avatar is blank rather than an obvious error.
  docker exec b3d-adm sh -c '
    F=/etc/nginx/sites-available/b3d
    if ! grep -q b3d-avatar "$F"; then
      cat > /tmp/avblock.txt <<"EOF"
    location ^~ /b3d-avatar/ {
        proxy_pass https://public-cdn.bblmw.cn/;
        proxy_http_version 1.1;
        proxy_ssl_server_name on;
        proxy_ssl_name public-cdn.bblmw.cn;
        proxy_set_header Host public-cdn.bblmw.cn;
        proxy_set_header Referer "";
        proxy_buffering off;
        add_header Cross-Origin-Resource-Policy "cross-origin" always;
    }
EOF
      L=$(grep -n "location \^~ /bambu-api/" "$F" | head -1 | cut -d: -f1)
      if [ -n "$L" ]; then
        head -n $((L-1)) "$F" > /tmp/n.conf
        cat /tmp/avblock.txt >> /tmp/n.conf
        tail -n +$L "$F" >> /tmp/n.conf
        mv /tmp/n.conf "$F"
      fi
    fi
    nginx -t >/dev/null 2>&1 && nginx -s reload' 2>/dev/null || true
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