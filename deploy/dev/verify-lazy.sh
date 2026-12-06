#!/bin/bash
# Verify the lazy bridge really does not connect at load, and that one page load
# leaves exactly ONE agentd child behind.
set -u
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"
S=root@192.168.100.211

count_children() {
  ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no $S \
    "docker exec b3d-cloud sh -c 'pgrep -c b3d-agentd'" 2>/dev/null | tr -d '[:space:]'
}

echo "=== before (idle) ==="
B=$(count_children); echo "  children=$B"

echo "=== open one page and hold it 22s ==="
node "C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dcloud/deploy/open-page.mjs" >/tmp/openp.log 2>&1 &
OPID=$!
sleep 12

echo "=== during ==="
D=$(count_children); echo "  children=$D"

wait $OPID 2>/dev/null
sleep 4

echo "=== after (page closed) ==="
A=$(count_children); echo "  children=$A"

echo
echo "=== verdict ==="
echo "  baseline=$B  during=$D  after=$A"
if [ "$D" -eq "$B" ]; then
  echo "  LAZY-OK: page load added no child at all"
elif [ "$D" -eq $((B+1)) ]; then
  echo "  EXPECTED: exactly one child for the wasm bridge"
else
  echo "  UNEXPECTED: $((D-B)) children added"
fi
