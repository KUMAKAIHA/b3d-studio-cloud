#!/bin/bash
# Trace the child that serves one session. Launch agentd under strace -f so the
# forked session inherits tracing, then make exactly one cloud call.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
SO=/opt/b3dgoal/plugin/x/libbambu_networking.so
SOCK=/tmp/b3ds2/agentd.sock
CFG=/tmp/b3ds2/agents

pkill -f "agentd $SOCK" 2>/dev/null
rm -rf /tmp/b3ds2; mkdir -p /tmp/b3ds2

setsid strace -f -tt -e trace=connect,sendto,sendmsg,socket,openat -o /tmp/b3ds2/trace.log \
  "$HERE/agentd" "$SOCK" "$SO" "$CFG" > /tmp/b3ds2/daemon.log 2>&1 &
SPID=$!

for i in $(seq 1 80); do [ -S "$SOCK" ] && break; sleep 0.1; done
[ -S "$SOCK" ] || { echo "FAIL no socket"; cat /tmp/b3ds2/daemon.log; kill $SPID 2>/dev/null; exit 1; }
echo "socket ready"

"$HERE/agentctl" "$SOCK" settle 5000 "" >/dev/null 2>&1
echo "--- one ticket_login ---"
"$HERE/agentctl" "$SOCK" ticket_login "eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJ4In0.abc" 2>&1 | tail -1
sleep 3

pkill -f "agentd $SOCK" 2>/dev/null
sleep 1
kill $SPID 2>/dev/null

echo "=== INET connect attempts ==="
grep 'connect(' /tmp/b3ds2/trace.log 2>/dev/null | grep -v 'AF_UNIX\|AF_NETLINK' | head -10
echo "=== socket() calls by family ==="
grep 'socket(' /tmp/b3ds2/trace.log 2>/dev/null | sed 's/.*socket(//' | cut -d, -f1 | sort | uniq -c | head
echo "=== opens of cert/ca files ==="
grep -iE 'cacert|\.pem|\.cer|ssl' /tmp/b3ds2/trace.log 2>/dev/null | head -10
echo "=== trace size ==="
wc -l < /tmp/b3ds2/trace.log 2>/dev/null
