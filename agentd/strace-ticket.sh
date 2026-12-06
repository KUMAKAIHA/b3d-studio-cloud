#!/bin/bash
# Does the plugin try to talk to the network at all during get_my_token?
# If strace shows no connect()/sendto() to :443, the request never leaves.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
SO=/opt/b3dgoal/plugin/x/libbambu_networking.so
SOCK=/tmp/b3dst/agentd.sock
CFG=/tmp/b3dst/agents

pkill -f "agentd $SOCK" 2>/dev/null
rm -rf /tmp/b3dst; mkdir -p /tmp/b3dst

which strace >/dev/null 2>&1 || { apt-get install -y strace >/dev/null 2>&1 || echo "NO_STRACE"; }

strace -f -e trace=network -o /tmp/b3dst/net.log \
  "$HERE/agentd" "$SOCK" "$SO" "$CFG" > /tmp/b3dst/daemon.log 2>&1 &
SPID=$!
for i in $(seq 1 60); do [ -S "$SOCK" ] && break; sleep 0.1; done
[ -S "$SOCK" ] || { echo "FAIL: no socket"; exit 1; }

echo "--- settle 3s ---"
"$HERE/agentctl" "$SOCK" settle 3000 "" | tail -1
echo "--- get_my_token with jwt-shaped ticket ---"
"$HERE/agentctl" "$SOCK" ticket_login "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiJ4In0.abc" | tail -1
sleep 2
pkill -f "agentd $SOCK"
sleep 1
kill $SPID 2>/dev/null

echo "--- network syscalls seen (filtered) ---"
grep -E 'connect\(|sendto\(|sendmsg\(' /tmp/b3dst/net.log 2>/dev/null | grep -v 'AF_UNIX\|AF_NETLINK' | head -20
echo "--- total network lines ---"
wc -l < /tmp/b3dst/net.log 2>/dev/null
echo "--- dns lookups ---"
grep -iE 'bambulab|bblmw|resolve' /tmp/b3dst/net.log 2>/dev/null | head -10
