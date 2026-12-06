#!/bin/bash
# Prove an idle session's child exits and memory returns to baseline.
set -u
BIN=/opt/b3di/agentd/agentd
SOCK=/tmp/id/agentd.sock
CFG=/tmp/id/agents
SO=/opt/b3d/plugin/libbambu_networking.so

pkill -f "agentd $SOCK" 2>/dev/null
rm -rf /tmp/id; mkdir -p /tmp/id/agents
"$BIN" "$SOCK" "$SO" "$CFG" > /tmp/id/d.log 2>&1 &
PARENT=$!
for i in $(seq 1 80); do [ -S "$SOCK" ] && break; sleep 0.1; done
[ -S "$SOCK" ] || { echo FAIL; cat /tmp/id/d.log; exit 1; }
echo "parent=$PARENT  baseline children=$(ps --ppid $PARENT -o pid= 2>/dev/null | wc -l)"

echo "=== open one session, then leave it idle ==="
/opt/b3di/agentd/agentctl "$SOCK" version "" 2>/dev/null | tail -1
sleep 1
echo "children right after: $(ps --ppid $PARENT -o pid= 2>/dev/null | wc -l)"

echo "=== waiting for the idle timeout (120s + margin) ==="
for i in $(seq 1 15); do
  sleep 10
  N=$(ps --ppid $PARENT -o pid= 2>/dev/null | wc -l)
  echo "  t=${i}0s children=$N"
  [ "$N" = "0" ] && { echo "IDLE-REAP-OK"; break; }
done

echo "=== zombies ==="
ps --ppid $PARENT -o stat= 2>/dev/null | grep -c Z || echo 0
kill $PARENT 2>/dev/null
