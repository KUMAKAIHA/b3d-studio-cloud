#!/bin/bash
# Verify the reaper fix: run 4 short sessions, then assert zero zombie children.
set -u
BIN=/opt/b3dfix/agentd/agentd
SOCK=/tmp/rp/agentd.sock
CFG=/tmp/rp/agents
SO=/opt/b3d/plugin/libbambu_networking.so

pkill -f "agentd $SOCK" 2>/dev/null
rm -rf /tmp/rp; mkdir -p /tmp/rp/agents
"$BIN" "$SOCK" "$SO" "$CFG" > /tmp/rp/d.log 2>&1 &
PARENT=$!
for i in $(seq 1 80); do [ -S "$SOCK" ] && break; sleep 0.1; done
[ -S "$SOCK" ] || { echo "FAIL no socket"; cat /tmp/rp/d.log; exit 1; }
echo "parent=$PARENT"

echo "=== 4 sequential sessions ==="
for i in 1 2 3 4; do
  /opt/b3dfix/agentd/agentctl "$SOCK" version "" 2>/dev/null | tail -1
done

sleep 2
echo "=== zombie check ==="
Z=$(ps --ppid $PARENT -o stat= 2>/dev/null | grep -c '^Z' || echo 0)
echo "zombie children of $PARENT: $Z"
ps --ppid $PARENT -o pid,stat,cmd 2>/dev/null | head -8

echo "=== memory per live child ==="
ps --ppid $PARENT -o pid,rss,stat 2>/dev/null | tail -5

kill $PARENT 2>/dev/null
echo "=== result ==="
[ "$Z" = "0" ] && echo "REAPER-OK (0 zombies)" || echo "REAPER-FAIL ($Z zombies)"
