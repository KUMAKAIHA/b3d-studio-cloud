#!/bin/bash
# Prune old bundle copies on the deploy target, keeping exactly what a rollback needs.
#
# Each copy is ~700 MB and the /opt partition has ~5.6 GB, so five copies fill it. Retention policy:
#   <www>            live            KEEP always
#   <www>.good       known-good      KEEP - the rollback of last resort, refreshed on each success
#   <www>.old        previous gen    KEEP ONE - superseded by .good but cheap insurance for one step
#   <www>.pre-*      per-run backups KEEP THE NEWEST ONE only, drop the rest
#   <www>.failed     rejected bundle KEEP ONE - for diagnosis, superseded on the next failure
#   <www>.prev2..4   legacy rotation REMOVE - release-to-202's older scheme, no longer produced here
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
KEY=${B3D_SSH_KEY:-$(to_win "$WS/.secrets/forxshell")}
HOST=${1:-192.168.100.211}
WWW=${B3D_WWW:-/opt/b3d/www}

[ -f "$KEY" ] || { echo "key not found: $KEY" >&2; exit 2; }
SSH() { ssh -i "$KEY" -p 22022 -o BatchMode=yes -o StrictHostKeyChecking=no "root@$HOST" "$@"; }

echo "== before =="
SSH "df -h /opt | tail -1 | awk '{print \"  disk: \"\$4}'; du -sh '$WWW'* 2>/dev/null | sed 's|.*/|  |'"

echo "== prune =="
# 1. legacy rotation dirs from the older script are never used now.
# www.prev duplicates www.old (both are the previous generation), and .prev2/3/4 belong to an
# older rotation scheme. Each costs ~700 MB on a ~5.6 GB partition, so none are kept.
SSH "rm -rf '$WWW.prev' '$WWW.prev2' '$WWW.prev3' '$WWW.prev4' 2>/dev/null || true"

# 2. keep only the NEWEST pre-* backup; the rest are superseded.
SSH "set -e; n=\$(ls -1dt '$WWW'.pre-* 2>/dev/null | wc -l); if [ \"\$n\" -gt 1 ]; then ls -1dt '$WWW'.pre-* | tail -n +2 | xargs -r rm -rf; echo \"  removed \"\$((n-1))\" older pre-* backups\"; else echo '  no older pre-* backups'; fi"

# 3. one .failed is enough.
SSH "set -e; f=\$(ls -1d '$WWW'.failed* 2>/dev/null | wc -l); [ \"\$f\" -le 1 ] && echo '  .failed count ok' || echo \"  warn: \"\$f\" .failed dirs\""

echo "== after =="
SSH "df -h /opt | tail -1 | awk '{print \"  disk: \"\$4}'; du -sh '$WWW'* 2>/dev/null | sed 's|.*/|  |'"
