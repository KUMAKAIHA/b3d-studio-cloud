#!/bin/bash
# Tidy deploy/: 134 scripts accumulated during development, most of them one-off probes.
# A newcomer cannot tell which of them are the delivery path.
#
# Keep (delivery path):
#   entrypoint.sh, Dockerfile-side helpers, nginx configs,
#   deploy-release.sh, deploy-latest-release.sh,
#   accept-b3dcloud.sh, accept-release.sh, switch-to-release.sh,
#   bundle-server.sh, fix-site-refs.sh, inject-session.sh, prune-sessions.sh,
#   b3d-login-bridge.js, patch-selftest.sh, cmake-sync-patch.py
#
# Move the rest to deploy/dev/ - still versioned and runnable, but not presented as the
# way to operate this.
set -u
cd "$(dirname "$0")"

KEEP='^(entrypoint\.sh|nginx.*\.conf|deploy-release\.sh|deploy-latest-release\.sh|accept-b3dcloud\.sh|accept-release\.sh|switch-to-release\.sh|bundle-server\.sh|fix-site-refs\.sh|inject-session\.sh|prune-sessions\.sh|b3d-login-bridge\.js|patch-selftest\.sh|cmake-sync-patch\.py|REORG\.sh)$'

mkdir -p dev
moved=0
for f in *; do
  [ -f "$f" ] || continue
  case "$f" in
    *.sh|*.mjs|*.js|*.py|*.conf) ;;
    *) continue ;;
  esac
  if echo "$f" | grep -qE "$KEEP"; then continue; fi
  git mv "$f" "dev/$f" 2>/dev/null || mv "$f" "dev/$f"
  moved=$((moved+1))
done
echo "moved $moved files to deploy/dev/"
echo
echo "kept in deploy/:"
ls -1 | grep -v '^dev$' | sed 's/^/  /'
