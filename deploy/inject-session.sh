#!/bin/bash
# Option A: start a session already signed in, using a config directory produced
# by a real BambuStudio login on a desktop machine.
#
# What the plugin writes into set_config_dir():
#   <dir>/BambuNetworkEngine.conf   local state, 32 bytes when signed out
#   <dir>/log/log/*.enc             its own encrypted log
# After a successful change_user() the session token lives in that same directory,
# encrypted by the plugin. Copying a signed-in directory in therefore starts the
# agent logged in, with no browser involved.
#
# usage: inject-session.sh <signed-in-config-dir> [session-label]
set -u
SRC="${1:?path to a signed-in BambuStudio config dir}"
LABEL="${2:-preseed}"
NAME=b3d-cloud

echo "=== sanity: does the source look signed in? ==="
if [ ! -d "$SRC" ]; then echo "FAIL: $SRC is not a directory"; exit 1; fi
ls -la "$SRC" | head -6
CONF="$SRC/BambuNetworkEngine.conf"
if [ -f "$CONF" ]; then
  SZ=$(stat -c%s "$CONF")
  echo "  BambuNetworkEngine.conf: $SZ bytes"
  if [ "$SZ" -le 32 ]; then
    echo "  WARNING: this looks like a signed-OUT state (bare minimum size)."
    echo "  Sign in with the desktop app first, then copy ~/.config/BambuStudio."
  fi
else
  echo "  WARNING: no BambuNetworkEngine.conf found"
fi

echo
echo "=== stage it where agentd will use it ==="
DEST="/opt/b3d/container-agents/$LABEL"
rm -rf "$DEST"
mkdir -p "$(dirname "$DEST")"
cp -a "$SRC" "$DEST"
chmod 700 "$DEST"
echo "  copied to $DEST"

echo
echo "=== prove the plugin accepts it ==="
docker exec $NAME sh -c "ls -la /var/lib/b3d/$LABEL 2>/dev/null | head -4" || true
echo
echo "  To make every new session start from this state, point agentd at it:"
echo "    B3D_AGENT_CFG=$DEST"
echo "  or copy it over a session dir before that session opens:"
echo "    cp -a $DEST/. /var/lib/b3d/agents/sNNNNNN/"
