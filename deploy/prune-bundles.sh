#!/bin/bash
# Prune bundle copies on a deploy target, keeping only what a rollback needs.
#
# Each copy is ~700 MB on a ~5.6 GB partition. Retention policy, one line per copy type:
#   <www>             live                KEEP always
#   <www>.pre-*       per-run backup      KEEP THE NEWEST ONLY
#   <www>.old         previous generation KEEP ONE - the distinct rollback target
#   <www>.rejected-*  what rollback-bundle.sh moved aside  KEEP THE NEWEST ONLY
#   <www>.failed      a bundle that failed health check    KEEP ONLY IF it differs from live
#   <www>.good        known-good           KEEP ONLY IF it differs from live
#   <www>.prev*       legacy rotation      REMOVE (older scheme, not produced by these scripts)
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
KEY_DEFAULT=$(to_win "$WS/.secrets/forxshell")
KEY=$(to_win "${B3D_SSH_KEY:-$KEY_DEFAULT}")
HOST=${1:-192.168.100.211}
WWW=${B3D_WWW:-/opt/b3d/www}

[ -f "$KEY" ] || { echo "key not found: $KEY" >&2; exit 2; }
SSH() { ssh -i "$KEY" -p 22022 -o BatchMode=yes -o StrictHostKeyChecking=no "root@$HOST" "$@"; }

echo "== before =="
SSH "df -h /opt | tail -1 | awk '{print \"  disk: \"\$4}'; du -sh '$WWW'* 2>/dev/null | sed 's|.*/|  |'"

echo "== prune =="
SSH "set -eu; W='$WWW'; \
L=\$(md5sum \"\$W/bambustudio.wasm\" 2>/dev/null | cut -d' ' -f1); \
echo \"  live md5: \$L\"; \
rm -rf \"\$W.prev\" \"\$W.prev2\" \"\$W.prev3\" \"\$W.prev4\" 2>/dev/null || true; \
for pat in pre- rejected-; do \
  n=\$(ls -1dt \"\$W\".\$pat* 2>/dev/null | wc -l); \
  if [ \"\$n\" -gt 1 ]; then ls -1dt \"\$W\".\$pat* | tail -n +2 | xargs -r rm -rf; echo \"  removed \$((n-1)) older .\$pat*\"; fi; \
done; \
for d in good failed; do \
  p=\"\$W.\$d\"; \
  if [ -d \"\$p\" ]; then \
    S=\$(md5sum \"\$p/bambustudio.wasm\" 2>/dev/null | cut -d' ' -f1); \
    if [ \"\$S\" = \"\$L\" ]; then rm -rf \"\$p\"; echo \"  removed .\$d (identical to live)\"; \
    else echo \"  kept .\$d (differs from live)\"; fi; \
  fi; \
done"

echo "== after =="
SSH "df -h /opt | tail -1 | awk '{print \"  disk: \"\$4}'; du -sh '$WWW'* 2>/dev/null | sed 's|.*/|  |'"