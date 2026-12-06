#!/bin/bash
# Does the official plugin actually reach Bambu Cloud from a headless agent?
# connect_server, then watch the callback events for a while.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
SO=/opt/b3dgoal/plugin/x/libbambu_networking.so
SOCK=/tmp/b3dc/agentd.sock
CFG=/tmp/b3dc/agents

pkill -f "agentd $SOCK" 2>/dev/null
rm -rf /tmp/b3dc; mkdir -p /tmp/b3dc
"$HERE/agentd" "$SOCK" "$SO" "$CFG" > /tmp/b3dc/daemon.log 2>&1 &
DPID=$!
for i in $(seq 1 60); do [ -S "$SOCK" ] && break; sleep 0.1; done
[ -S "$SOCK" ] || { echo "FAIL: no socket"; cat /tmp/b3dc/daemon.log; exit 1; }
echo "socket ready"

echo "=== baseline ==="
"$HERE/agentctl" "$SOCK" version  ""        | tail -1
"$HERE/agentctl" "$SOCK" server_connected "" | tail -1

echo "=== connect_server + listen 12s ==="
"$HERE/agentctl" "$SOCK" connect_server "" 12 2>&1
echo "=== server_connected after ==="
"$HERE/agentctl" "$SOCK" server_connected "" | tail -1
echo "=== host ==="
"$HERE/agentctl" "$SOCK" host "" | tail -1

kill $DPID 2>/dev/null; wait $DPID 2>/dev/null
echo "--- daemon log ---"; head -20 /tmp/b3dc/daemon.log
