#!/bin/bash
# Roll the live bundle back to the previous generation (<www>.old).
#
# deploy-bundle.sh produces <www>.old on every successful swap and its final message calls that 'the
# rollback target' - but nothing could actually restore from it. A backup with no restore path is not a
# backup; it is disk usage. This is the missing half.
#
# What it does:
#   1. verify <www>.old exists and looks like a real bundle (wasm + data, plausible sizes)
#   2. move the current live tree aside as <www>.rejected-<timestamp> (never deleted - if the rollback
#      was a mistake, the newer bundle is still on disk)
#   3. move <www>.old into place and restart the EXISTING container
#   4. verify health; if the rollback itself fails, put the previous live tree back
#
# Usage: bash deploy/rollback-bundle.sh [host]
# Env:   B3D_CONTAINER default b3d-cloud | B3D_WWW default /opt/b3d/www
#        B3D_PORT default 8140 | B3D_SSH_KEY default resolved next to this script
set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/.." && pwd)
WS=$(cd "$REPO/.." && pwd)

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
HOST=${1:-192.168.100.211}
C=${B3D_CONTAINER:-b3d-cloud}
WWW=${B3D_WWW:-/opt/b3d/www}
PORT=${B3D_PORT:-8140}
STAMP=$(date -u +%Y%m%d-%H%M%S)

[ -f "$KEY" ] || { echo "key not found: $KEY" >&2; exit 2; }
SSH() { ssh -i "$KEY" -p 22022 -o BatchMode=yes -o StrictHostKeyChecking=no "root@$HOST" "$@"; }

echo "== target: $HOST  container=$C  www=$WWW  port=$PORT"

echo "== 1. verify <www>.old is a usable bundle =="
SSH "set -e; O='$WWW.old'; [ -d \"\$O\" ] || { echo '  no $WWW.old - nothing to roll back to'; exit 1; }"
SSH "set -e; O='$WWW.old'; w=\$(stat -c %s \"\$O/bambustudio.wasm\" 2>/dev/null || echo 0); d=\$(stat -c %s \"\$O/bambustudio.data\" 2>/dev/null || echo 0); n=\$(strings \"\$O/bambustudio.wasm\" 2>/dev/null | grep -o 'b3d_cloud_[a-z_]*' | sort -u | wc -l); echo \"  candidate: wasm=\$w data=\$d cloud_symbols=\$n\"; [ \"\$w\" -ge 40000000 ] || { echo '  ERROR: old bundle wasm looks wrong'; exit 1; }; [ \"\$d\" -ge 250000000 ] || { echo '  ERROR: old bundle data looks wrong'; exit 1; }"

oldmd5=$(SSH "md5sum '$WWW.old/bambustudio.wasm' | cut -d' ' -f1")
livemd5=$(SSH "md5sum '$WWW/bambustudio.wasm' | cut -d' ' -f1")
echo "  old:  $oldmd5"
echo "  live: $livemd5"
if [ "$oldmd5" = "$livemd5" ]; then
  echo "  the two are identical - rolling back would change nothing. Aborting."
  exit 1
fi

echo "== 2. move the current live tree aside (kept, not deleted) =="
SSH "set -e; A='$WWW.rejected-$STAMP'; mv '$WWW' \"\$A\"; echo \"  previous live kept at \$A\""

echo "== 3. put <www>.old in place and restart =="
SSH "set -e; mv '$WWW.old' '$WWW'; docker restart '$C' >/dev/null; echo '  swapped and restarted'"

echo "== 4. verify, undo the rollback if it fails =="
ok=0
for i in 1 2 3 4 5 6; do
  sleep 5
  code=$(SSH "curl -sk -o /dev/null -w '%{http_code}' https://127.0.0.1:$PORT/healthz" || true)
  echo "  healthz=$code (attempt $i)"
  if [ "$code" = "200" ]; then ok=1; break; fi
done

if [ "$ok" != "1" ]; then
  echo "  ROLLBACK ITSELF FAILED - restoring the newer bundle"
  SSH "set -e; mv '$WWW' '$WWW.failed-rollback'; mv '$WWW.rejected-$STAMP' '$WWW'; docker restart '$C' >/dev/null"
  echo "  restored the bundle that was live before this rollback"
  exit 1
fi

nowmd5=$(SSH "md5sum '$WWW/bambustudio.wasm' | cut -d' ' -f1")
echo "  live is now: $nowmd5"
if [ "$nowmd5" != "$oldmd5" ]; then
  echo "  ERROR: served bundle is not the one we rolled back to"
  exit 1
fi
echo "== OK: rolled back to the previous generation on $HOST"
echo "   the newer bundle is preserved at $WWW.rejected-$STAMP"
