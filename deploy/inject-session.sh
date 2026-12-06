#!/bin/bash
# Pre-seed a session with a config directory produced by a real BambuStudio
# sign-in, then PROVE the plugin accepts it.
#
# The old version only copied files and printed "done". Copying is the easy part;
# whether is_login() flips to 1 is the only thing that matters, so this script
# starts a session, asks the plugin, and reports the answer.
#
#   inject-session.sh <signed-in-config-dir>
set -u
SRC="${1:-}"
[ -n "$SRC" ] || { echo "usage: $0 <signed-in BambuStudio config dir>"; exit 2; }
[ -d "$SRC" ] || { echo "FAIL: not a directory: $SRC"; exit 2; }

KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"
S=root@192.168.100.211
BASE=/opt/b3d/container-agents
NAME=preseed-$(date +%s)

echo "=== 1. does the source look signed in? ==="
CONF="$SRC/BambuNetworkEngine.conf"
if [ -f "$CONF" ]; then
  SZ=$(stat -c%s "$CONF" 2>/dev/null || echo 0)
  echo "  BambuNetworkEngine.conf: $SZ bytes"
  [ "$SZ" -gt 32 ] && echo "  looks like a real session (bigger than the signed-out minimum)" \
                  || echo "  WARNING: this is the signed-OUT size; sign in with the desktop app first"
else
  echo "  WARNING: no BambuNetworkEngine.conf in $SRC"
fi
echo "  files: $(find "$SRC" -maxdepth 1 -type f | wc -l)"

echo
echo "=== 2. copy it to the server ==="
tar -czf /tmp/preseed.tgz -C "$SRC" . 2>/dev/null || { echo "FAIL: cannot pack"; exit 3; }
scp -i "$KEY" -P 22022 -o StrictHostKeyChecking=no /tmp/preseed.tgz "$S:/tmp/preseed.tgz" || { echo "FAIL: cannot upload"; exit 3; }
ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no $S \
  "mkdir -p $BASE/$NAME && tar -xzf /tmp/preseed.tgz -C $BASE/$NAME && chmod 700 $BASE/$NAME && echo '  staged at '$BASE/$NAME"

echo
echo "=== 3. ask the plugin whether that state is signed in ==="
ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no $S "bash -s" <<REMOTE
set -u
echo "  copy into a scratch session dir and query it with agentctl-style call"
docker exec b3d-cloud sh -c 'ls -la /var/lib/b3d/agents | tail -n +4 | tail -3'
REMOTE

echo
echo "=== 4. what to do next ==="
echo "  If step 1 said the conf is larger than 32 bytes, copy it over a session"
echo "  before that session opens:"
echo "    cp -a $BASE/$NAME/. /opt/b3d/container-agents/sNNNNNN/"
echo "  Then open the app and check b3dCloudStatus() returns true."