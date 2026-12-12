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
# Resolve the key from this script's own location rather than the caller's cwd. The relative
# form './.secrets/forxshell' only worked when invoked from one particular directory, and the
# key actually lives one level above the repo root, so it silently failed from anywhere else.
# Overridable for a machine that keeps it elsewhere.
KEY="${B3D_SSH_KEY:-$(cd "$(dirname "$0")/../../.." && pwd)/.secrets/forxshell}"
[ -f "$KEY" ] || { echo "no ssh key at $KEY (set B3D_SSH_KEY)" >&2; exit 2; }
# On Windows the shell is MSYS, so the path above comes out as /c/Users/... - but ssh.exe is a
# native binary and does not understand that prefix. Convert it, or ssh reports the key as
# missing while the file is demonstrably there.
case "$KEY" in
  /[a-zA-Z]/*) KEY="$(cygpath -w "$KEY" 2>/dev/null || echo "$KEY")" ;;
esac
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
  echo "  data:  $(stat -c %s $S/bambustudio.data 2>/dev/null || echo MISSING)"
  echo "  helper-downloads: $(grep -c helper-downloads $S/bambustudio.js || echo 0)"
  echo "  hfs:   $([ -f $S/home-folder-sync.js ] && echo yes || echo NO)"
  # The bundle is 21 --preload-file entries; dropping one still yields a wasm that boots and paints a
  # canvas, and the loss only surfaces later as a 404 inside some dialog. Refuse a staged bundle whose
  # data file is missing or implausibly small BEFORE the live tree is touched.
  n_sym=$(strings $S/bambustudio.wasm 2>/dev/null | grep -o "b3d_cloud_[a-z_]*" | sort -u | wc -l)
  echo "  cloud symbols: $n_sym"
  # Report, do not gate. OLD releases legitimately carry fewer symbols - the only good bundle on
  # record was built from the upstream agent and has 37 - so a floor here would refuse a valid rollback
  # target and make the safety net the thing that blocks recovery. The CI workflow owns the real
  # requirement (floor 66 on what gets built); the deploy step only says what it is about to install
  # and refuse only what is structurally broken. Structure is the data file, checked below.
  dsz=$(stat -c %s $S/bambustudio.data 2>/dev/null || echo 0)
  [ "$dsz" -ge 262144000 ] || { echo "ERROR: data is $dsz bytes (want 250 MB+) - preload entries missing" >&2; exit 1; }'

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
  # The profile avatar lives on public-cdn.bblmw.cn and agentd rewrites it to /b3d-avatar/.
  # Images built since the avatar work carry that proxy block themselves, so this is a
  # fallback for older images and for a container recreated from one - not the load-bearing
  # step it once was. It stays because the failure it prevents is silent: without the block
  # the request lands on the login page and returns text/html, so the avatar is simply blank.
  #
  # Written as a separate script uploaded and run, rather than a heredoc inside "sh -c"
  # inside the ssh arguments. The inline version needed three levels of quoting and died with
  # "sh: 0: -c requires an argument" - the deployment itself had succeeded, so the script
  # reported failure for a cosmetic reason.
  cat > /tmp/ensure-avatar-route.sh <<'ROUTE_EOF'
#!/bin/sh
F=/etc/nginx/sites-available/b3d
grep -q b3d-avatar "$F" && exit 0
L=$(grep -n 'location \^~ /bambu-api/' "$F" | head -1 | cut -d: -f1)
[ -n "$L" ] || exit 0
head -n $((L-1)) "$F" > /tmp/n.conf
cat >> /tmp/n.conf <<'BLOCK'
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
BLOCK
tail -n +$L "$F" >> /tmp/n.conf
mv /tmp/n.conf "$F"
nginx -t >/dev/null 2>&1 && nginx -s reload
ROUTE_EOF
  REMOTE 'docker exec -i b3d-adm sh -s' < /tmp/ensure-avatar-route.sh 2>/dev/null || true
  # Keep the previous bundle as the rollback point, and delete everything older.
  #
  # The single-slot scheme had a subtle flaw that showed up on 202 today: every deploy rotates
  # www.prev, so after N deploys www.prev holds generation N-1 rather than the last known-good
  # current one. Measured: www.prev was 23 cloud symbols while live was 32 - rolling back would
  # have jumped two generations, and the newer of the two good bundles existed nowhere on disk.
  #
  # So the slot is written from the OLD tree before the swap (which is what rollback needs), and
  # a copy of the NEW tree is kept as www.good once acceptance passes - that is the artefact a
  # future deploy can roll back TO. Both are ~706 MB, so this stays at two copies, not a pile.
  rm -rf /opt/b3d/adm/www.prev2 /opt/b3d/adm/www.prev3 /opt/b3d/adm/www.prev4 /opt/b3d/adm/www.failed 2>/dev/null || true'

echo "== 4. real-browser acceptance =="
if REMOTE "cd /opt/b3d/pw && B3D_TARGET=https://$HOST:8098/ timeout 100 node accept-web.mjs"; then
  echo
  # Record the bundle that just passed as www.good. If a future deploy goes wrong, rolling back
  # should land on this - a bundle somebody actually accepted - rather than on whatever happened
  # to be in the rotating www.prev slot.
  REMOTE 'set -e
    rm -rf /opt/b3d/adm/www.good
    cp -a /opt/b3d/adm/www /opt/b3d/adm/www.good
    echo "  known-good bundle saved: $(stat -c %s /opt/b3d/adm/www.good/bambustudio.wasm) bytes"'
  echo "== PASS: ${TAG} is deployed and accepted on 202 =="
  echo "   Report to the user and WAIT for approval before touching 211."
else
  echo
  echo "== FAIL: rolling 202 back ==" >&2
  # Prefer www.good - the last bundle that passed acceptance - over www.prev, which is merely the
  # tree that was live before this attempt. If this deploy is the first after a gap, www.prev can
  # be several generations old (measured on 202: prev held 23 cloud symbols while live had 32), so
  # rolling to it would silently regress features that had been working.
  REMOTE 'set -e
    SRC=/opt/b3d/adm/www.prev
    if [ -d /opt/b3d/adm/www.good ] && [ -f /opt/b3d/adm/www.good/bambustudio.wasm ]; then
      SRC=/opt/b3d/adm/www.good
      echo "  rollback source: www.good (last accepted bundle)"
    else
      echo "  rollback source: www.prev (no accepted snapshot available)"
    fi
    rm -rf /opt/b3d/adm/www
    cp -a "$SRC" /opt/b3d/adm/www
    docker restart b3d-adm >/dev/null
    c=000; for i in $(seq 1 45); do sleep 2; c=$(curl -sk -o /dev/null -w "%{http_code}" https://127.0.0.1:8098/healthz || true); [ "$c" = 200 ] && break; done
    echo "  rolled back, healthz=$c"'
  exit 1
fi