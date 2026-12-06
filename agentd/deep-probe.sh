#!/bin/bash
# Evidence gathering without strace (strace on this plugin's fork pattern kills it):
#   1. does the plugin ever write its own log body?
#   2. what does it need that we are not giving it? (zenity showed up already)
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
SO=/opt/b3dgoal/plugin/x/libbambu_networking.so
SOCK=/tmp/b3dd/agentd.sock
CFG=/tmp/b3dd/agents

pkill -f "agentd $SOCK" 2>/dev/null
rm -rf /tmp/b3dd; mkdir -p /tmp/b3dd
"$HERE/agentd" "$SOCK" "$SO" "$CFG" > /tmp/b3dd/daemon.log 2>&1 &
DPID=$!
for i in $(seq 1 60); do [ -S "$SOCK" ] && break; sleep 0.1; done
[ -S "$SOCK" ] || { echo FAIL; exit 1; }

"$HERE/agentctl" "$SOCK" settle 4000 "" >/dev/null
"$HERE/agentctl" "$SOCK" ticket_login "eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJ4In0.abc" >/dev/null 2>&1
sleep 3

echo "=== files the plugin created ==="
find /tmp/b3dd/agents -type f | head -20
echo "=== sizes ==="
find /tmp/b3dd/agents -type f -exec ls -la {} \; 2>/dev/null | head -20
echo "=== head of enc log ==="
for f in $(find /tmp/b3dd/agents -name '*.enc' | head -1); do xxd "$f" 2>/dev/null | head -6; done

echo "=== plugin's own stderr/stdout ==="
head -20 /tmp/b3dd/daemon.log

echo "=== does it want a display / dbus / XDG ==="
env | grep -iE 'DISPLAY|XDG|DBUS|HOME' | head
echo "HOME=$HOME"

kill $DPID 2>/dev/null; wait $DPID 2>/dev/null
