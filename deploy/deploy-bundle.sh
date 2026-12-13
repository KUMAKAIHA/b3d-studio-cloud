#!/bin/bash
# Deploy a wasm bundle to the production host WITHOUT compose.
#
# Why not compose: on 211 the compose file declares container_name b3d-cloud with ports
# 8140:8100 + 8141:8101, while the live container comes from a LOCAL image (b3d-cloud-new) and
# carries no compose project label. Compose does not recognise it, so 'docker compose up -d'
# would attempt a SECOND container with the same name and an already-bound port.
#
# Steps, each reversible:
#   1. back up the live bundle as <www>.pre-<tag>
#   2. stage and verify the new bundle (before anything live changes)
#   3. swap by rename, restart the EXISTING container
#   4. verify health + served symbols; on failure restore the pre-<tag> backup and restart
#   5. on success, refresh <www>.good so the next failure has a known-good target, not just the
#      immediately-previous generation (www.prev rotates and can drift several generations back)
#
# Usage: bash deploy/deploy-bundle.sh <release-tag> [host]
# Env:   B3D_CONTAINER default b3d-cloud | B3D_WWW default /opt/b3d/www
#        B3D_PORT default 8140 | B3D_SSH_KEY default resolved next to this script
set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/.." && pwd)
WS=$(cd "$REPO/.." && pwd)

# The ssh binary here is native Windows: it does not resolve MSYS /c/... paths, warns that the
# identity file is inaccessible, and then falls back to another key. The connection still works,
# which makes the wrong key invisible. Convert before passing it.
to_win() {
  case "$1" in
    /[a-zA-Z]/*) printf '%s:/%s\n' "$(printf '%s' "$1" | cut -c2 | tr 'a-z' 'A-Z')" "$(printf '%s' "$1" | cut -c4-)" ;;
    *) printf '%s\n' "$1" ;;
  esac
}
KEY=${B3D_SSH_KEY:-$(to_win "$WS/.secrets/forxshell")}
TAG=${1:?usage: deploy-bundle.sh <release-tag> [host]}
HOST=${2:-192.168.100.211}
C=${B3D_CONTAINER:-b3d-cloud}
WWW=${B3D_WWW:-/opt/b3d/www}
PORT=${B3D_PORT:-8140}

[ -f "$KEY" ] || { echo "key not found: $KEY" >&2; exit 2; }

SSH() { ssh -i "$KEY" -p 22022 -o BatchMode=yes -o StrictHostKeyChecking=no "root@$HOST" "$@"; }

# The backup lives on the REMOTE host, so cleanup must run there. A local rm -rf against
# /opt/b3d/... succeeds and removes nothing. SWAPPED is set once the live tree is replaced; from
# then the backup is the rollback path and must be kept.
cleanup() {
  rc=$?
  if [ -z "${SWAPPED:-}" ]; then
    SSH "rm -rf '$WWW.pre-$TAG'" >/dev/null 2>&1 || true
  fi
  exit $rc
}
trap cleanup EXIT

echo "== target: $HOST  container=$C  www=$WWW  port=$PORT  tag=$TAG"

echo "== 1. back up the live bundle =="
SSH "set -e; [ -d '$WWW' ] || { echo '  no live bundle at $WWW'; exit 1; }; rm -rf '$WWW.pre-$TAG'; cp -a '$WWW' '$WWW.pre-$TAG'; echo '  backup at $WWW.pre-$TAG'; du -sh '$WWW.pre-$TAG' | awk '{print \"  size: \"\$1}'"

echo "== 2. stage and verify, before touching the live tree =="
SSH "set -e; rm -rf /tmp/stage-$TAG; mkdir -p /tmp/stage-$TAG; cd /tmp/stage-$TAG; curl -sL -o s.tgz 'https://github.com/KUMAKAIHA/b3d-studio-cloud/releases/download/$TAG/site.tar.gz'; tar xzf s.tgz; rm -f s.tgz; w=\$(stat -c %s bambustudio.wasm); d=\$(stat -c %s bambustudio.data); n=\$(strings bambustudio.wasm | grep -o 'b3d_cloud_[a-z_]*' | sort -u | wc -l); echo \"  wasm=\$w data=\$d cloud_symbols=\$n\"; [ \"\$w\" -ge 40000000 ] || { echo 'ERROR: wasm too small'; exit 1; }; [ \"\$d\" -ge 250000000 ] || { echo 'ERROR: data too small'; exit 1; }; [ \"\$n\" -ge 60 ] || { echo 'ERROR: too few cloud symbols'; exit 1; }"

SWAPPED=1
echo "== 3. swap and restart =="
SSH "set -e; rm -rf '$WWW.old'; mv /tmp/stage-$TAG '$WWW.new'; mv '$WWW' '$WWW.old'; mv '$WWW.new' '$WWW'; docker restart '$C' >/dev/null; echo '  swapped and restarted'"

echo "== 4. verify, roll back on failure =="
ok=0
for i in 1 2 3 4 5 6; do
  sleep 5
  code=$(SSH "curl -sk -o /dev/null -w '%{http_code}' https://127.0.0.1:$PORT/healthz" || true)
  echo "  healthz=$code (attempt $i)"
  # if/then, not "[ ] && { }": under set -e the && form leaves the failed test as the loop body
  # status, which terminates the script on the LAST iteration and skips the rollback below.
  if [ "$code" = "200" ]; then ok=1; break; fi
done

if [ "$ok" != "1" ]; then
  echo "  HEALTH FAILED - rolling back"
  SSH "set -e; rm -rf '$WWW.failed'; mv '$WWW' '$WWW.failed'; mv '$WWW.pre-$TAG' '$WWW'; docker restart '$C' >/dev/null"
  echo "  rolled back from $WWW.pre-$TAG; failed bundle kept at $WWW.failed"
  exit 1
fi

served=$(SSH "strings '$WWW/bambustudio.wasm' | grep -o 'b3d_cloud_[a-z_]*' | sort -u | wc -l")
echo "  cloud symbols now served: $served"

echo "== 5. refresh www.good so the next failure has a known-good target =="
SSH "set -e; if [ -d '$WWW.good' ]; then mv '$WWW.good' /tmp/gg-old.\$\$ 2>/dev/null || true; fi; cp -a '$WWW' '$WWW.good'; echo '  www.good refreshed from the accepted bundle'; du -sh '$WWW.good' | awk '{print \"  size: \"\$1}'"

echo "== OK: $TAG deployed to $HOST (backup kept at $WWW.pre-$TAG)"