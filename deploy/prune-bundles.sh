#!/bin/bash
# Prune bundle copies on a deploy target, keeping only what a rollback needs.
#
# Each copy is ~700 MB on a ~5.6 GB partition; a single deploy otherwise leaves five of them and
# ~2.8 GB free. Retention policy:
#   <www>          live                KEEP always
#   <www>.pre-*    per-run backup      KEEP THE NEWEST ONE
#   <www>.old      previous generation KEEP ONE (the distinct rollback target)
#   <www>.good     known-good          KEEP ONLY IF it differs from live; after a success it is a
#                                      duplicate of the running tree and buys nothing
#   <www>.failed   rejected bundle     KEEP ONLY IF it differs from live; a rejection that matches
#                                      what is now deployed is stale evidence
#   <www>.prev*    legacy rotation     REMOVE (older scheme, never produced by deploy-bundle.sh)
#
# Usage: bash deploy/prune-bundles.sh [host]
# Env:   B3D_WWW default /opt/b3d/www | B3D_SSH_KEY default resolved next to this script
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
WWW=${B3D_WWW:-/opt/b3d/www}

[ -f "$KEY" ] || { echo "key not found: $KEY" >&2; exit 2; }
SSH() { ssh -i "$KEY" -p 22022 -o BatchMode=yes -o StrictHostKeyChecking=no "root@$HOST" "$@"; }

echo "== before =="
SSH "df -h /opt | tail -1 | awk '{print \"  disk: \"\$4}'; du -sh '$WWW'* 2>/dev/null | sed 's|.*/|  |'"

echo "== prune (remote) =="
SSH "set -eu; W='$WWW'; \
L=\$(md5sum \"\$W/bambustudio.wasm\" 2>/dev/null | cut -d' ' -f1); \
echo \"  live md5: \$L\"; \
rm -rf \"\$W.prev\" \"\$W.prev2\" \"\$W.prev3\" \"\$W.prev4\" 2>/dev/null || true; \
n=\$(ls -1dt \"\$W\".pre-* 2>/dev/null | wc -l); \
if [ \"\$n\" -gt 1 ]; then ls -1dt \"\$W\".pre-* | tail -n +2 | xargs -r rm -rf; echo \"  removed \$((n-1)) older pre-* backup(s)\"; fi; \
for d in good failed; do \
  p=\"\$W.\$d\"; \
  if [ -d \"\$p\" ]; then \
    S=\$(md5sum \"\$p/bambustudio.wasm\" 2>/dev/null | cut -d' ' -f1); \
    if [ \"\$S\" = \"\$L\" ]; then rm -rf \"\$p\"; echo \"  removed .\$d (identical to live, no rollback value)\"; \
    else echo \"  kept .\$d (differs from live: \${S%????????????????????????????}...)\"; fi; \
  fi; \
done"

echo "== after =="
SSH "df -h /opt | tail -1 | awk '{print \"  disk: \"\$4}'; du -sh '$WWW'* 2>/dev/null | sed 's|.*/|  |'"
