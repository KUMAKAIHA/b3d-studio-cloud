#!/bin/bash
# Deploy a wasm bundle to the production host WITHOUT compose.
#
# Why not compose: on 211 the compose file declares container_name b3d-cloud with ports 8140:8100 +
# 8141:8101, while the live container comes from a LOCAL image and carries no compose project label.
# Compose does not recognise it, so 'up -d' would attempt a SECOND container with the same name and an
# already-bound port. On a host whose bundle exists in one copy, that is the wrong tool.
#
# Steps, each reversible:
#   1. back up the live bundle as <www>.pre-<tag>
#   2. stage and verify the new bundle (before anything live changes)
#   3. swap by rename, restart the EXISTING container, keep the old tree as <www>.old
#   4. verify health; on failure restore <www>.pre-<tag> and restart
#   5. on success drop <www>.pre-<tag>: after the swap it is byte-identical to <www>.old, which is
#      already the rollback target. Keeping both cost 700 MB per deploy and took the partition from
#      4.2 GB free to 683 MB across two consecutive deploys.
#
# Usage: bash deploy/deploy-bundle.sh <release-tag> [host]
# Env:   B3D_CONTAINER default b3d-cloud | B3D_WWW default /opt/b3d/www
#        B3D_PORT default 8140 | B3D_SSH_KEY default resolved next to this script
set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/.." && pwd)
WS=$(cd "$REPO/.." && pwd)

# The ssh binary here is native Windows: it does not resolve MSYS /c/... paths, warns that the identity
# file is inaccessible, and falls back to another key. The connection still succeeds, which makes the
# wrong key invisible. Convert before passing it.
to_win() {
  case "$1" in
    /[a-zA-Z]/*) printf '%s:/%s\n' "$(printf '%s' "$1" | cut -c2 | tr 'a-z' 'A-Z')" "$(printf '%s' "$1" | cut -c4-)" ;;
    *) printf '%s\n' "$1" ;;
  esac
}
# Convert whatever we end up with: a caller-supplied B3D_SSH_KEY may still be an MSYS path,
# and the native ssh would silently ignore it and use another key instead.
KEY_DEFAULT=$(to_win "$WS/.secrets/forxshell")
KEY=$(to_win "${B3D_SSH_KEY:-$KEY_DEFAULT}")
TAG=${1:?usage: deploy-bundle.sh <release-tag> [host]}
HOST=${2:-192.168.100.211}
C=${B3D_CONTAINER:-b3d-cloud}
WWW=${B3D_WWW:-/opt/b3d/www}
PORT=${B3D_PORT:-8140}

[ -f "$KEY" ] || { echo "key not found: $KEY" >&2; exit 2; }
SSH() { ssh -i "$KEY" -p 22022 -o BatchMode=yes -o StrictHostKeyChecking=no "root@$HOST" "$@"; }

# The backup lives on the REMOTE host, so cleanup must run there: a local rm -rf against /opt/b3d/...
# succeeds and removes nothing. SWAPPED gates it - once the live tree is replaced, the backup is the
# rollback path and must survive until step 5 decides otherwise.
cleanup() {
  rc=$?
  if [ -z "${SWAPPED:-}" ]; then
    SSH "rm -rf '$WWW.pre-$TAG'" >/dev/null 2>&1 || true
  fi
  exit $rc
}
trap cleanup EXIT

echo "== target: $HOST  container=$C  www=$WWW  port=$PORT  tag=$TAG"

# Step 0 exists because this script would otherwise have a silent failure mode: it writes to $WWW and
# swaps by rename, assuming $WWW is what the container reads. On 211 the container mounts a docker
# VOLUME and the host directory named /opt/b3d/www is a stale copy - the script would stage, verify,
# swap and restart successfully while the served bundle never changed, and every check would pass.
# Run deploy/find-served-path.sh <host> to obtain the right B3D_WWW.
if [ "${B3D_SKIP_REACHABILITY:-0}" != "1" ]; then
  echo "== 0. prove writes to $WWW reach the container =="
  P=".b3d-pre-$$"
  SSH "echo preflight > '$WWW/$P'" >/dev/null 2>&1 || true
  seen=$(SSH "docker exec '$C' test -f '$WWW/$P' && echo YES || echo NO")
  SSH "rm -f '$WWW/$P'" >/dev/null 2>&1 || true
  SSH "docker exec '$C' rm -f '$WWW/$P'" >/dev/null 2>&1 || true
  if [ "$seen" != "YES" ]; then
    echo "  BLOCKER: $WWW is not what the container serves." >&2
    echo "  Run deploy/find-served-path.sh $HOST, then set B3D_WWW to the SERVED_PATH it prints." >&2
    exit 3
  fi
  echo "  reachable: YES"
fi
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
  # if/then, not "[ ] && { }": under set -e the && form leaves the failed test as the loop body status,
  # which terminates the script on the LAST iteration and skips the rollback.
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

echo "== 5. drop the now-redundant pre-backup =="
# After the swap, <www>.pre-<tag> holds exactly what <www>.old holds - the backup was taken from the
# tree that .old now is. Verified by md5 on the test host before writing this. Keeping both doubled the
# cost of every successful deploy for no extra rollback value.
SSH "set -e; rm -rf '$WWW.pre-$TAG'; echo '  removed pre-$TAG (identical to .old)'; if [ -d '$WWW.good' ]; then L=\$(md5sum '$WWW/bambustudio.wasm' | cut -d' ' -f1); S=\$(md5sum '$WWW.good/bambustudio.wasm' 2>/dev/null | cut -d' ' -f1); if [ \"\$S\" = \"\$L\" ]; then rm -rf '$WWW.good'; echo '  removed .good (identical to live)'; fi; fi"

echo "== OK: $TAG deployed to $HOST (rollback target: $WWW.old)"
