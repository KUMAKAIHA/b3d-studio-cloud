#!/bin/bash
# Verify the crash-isolated login_cmd path: the plugin segfaults pre-login,
# so the session must survive and report the error instead of dying.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
SO=/opt/b3dgoal/plugin/x/libbambu_networking.so
SOCK=/tmp/b3dt/agentd.sock
CFG=/tmp/b3dt/agents

pkill -f "agentd $SOCK" 2>/dev/null
rm -rf /tmp/b3dt; mkdir -p /tmp/b3dt

"$HERE/agentd" "$SOCK" "$SO" "$CFG" > /tmp/b3dt/daemon.log 2>&1 &
DPID=$!
for i in $(seq 1 60); do [ -S "$SOCK" ] && break; sleep 0.1; done
[ -S "$SOCK" ] || { echo "FAIL: no socket"; cat /tmp/b3dt/daemon.log; exit 1; }
echo "socket ready (pid $DPID)"

q() { printf '%-16s -> ' "$1"; timeout 20 "$HERE/agentctl" "$SOCK" "$1" "" 2>&1 | tr '\n' ' '; echo; }

q version
q is_login
q login_cmd
q logout_cmd
q is_login
q host
q server_connected

echo "--- daemon still alive? ---"
kill -0 $DPID 2>/dev/null && echo "YES pid=$DPID" || echo "NO (daemon died)"
echo "--- daemon log ---"
head -10 /tmp/b3dt/daemon.log
kill $DPID 2>/dev/null
wait $DPID 2>/dev/null
echo done
