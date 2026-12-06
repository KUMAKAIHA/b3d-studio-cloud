#!/bin/bash
# Is the plugin even opening a TCP socket when an HTTP-backed call runs?
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
SO=/opt/b3dgoal/plugin/x/libbambu_networking.so
SOCK=/tmp/b3dn/agentd.sock
CFG=/tmp/b3dn/agents

pkill -f "agentd $SOCK" 2>/dev/null
rm -rf /tmp/b3dn; mkdir -p /tmp/b3dn
"$HERE/agentd" "$SOCK" "$SO" "$CFG" > /tmp/b3dn/daemon.log 2>&1 &
DPID=$!
for i in $(seq 1 60); do [ -S "$SOCK" ] && break; sleep 0.1; done
[ -S "$SOCK" ] || { echo "FAIL"; exit 1; }

"$HERE/agentctl" "$SOCK" settle 3000 "" >/dev/null

echo "=== sockets BEFORE any cloud call ==="
ss -tnp 2>/dev/null | grep -E ":$DPID|pid=$DPID" | head -5
echo "(count: $(ss -tnp 2>/dev/null | grep -c "pid=$DPID"))"

echo "=== print_info (pure HTTP) ==="
"$HERE/agentctl" "$SOCK" print_info "" | tail -1
sleep 2
echo "=== sockets AFTER print_info ==="
ss -tnp 2>/dev/null | grep "pid=$DPID" | head -8

echo "=== bind_ticket ==="
"$HERE/agentctl" "$SOCK" bind_ticket "" | tail -1
sleep 2

echo "=== all TCP states for daemon ==="
ss -tanp 2>/dev/null | grep "pid=$DPID" | head -10
echo "=== daemon child pids ==="
pgrep -P $DPID | head -3

kill $DPID 2>/dev/null; wait $DPID 2>/dev/null
echo "--- log ---"; grep -v 'set_cert\|set_extra' /tmp/b3dn/daemon.log | head -8
