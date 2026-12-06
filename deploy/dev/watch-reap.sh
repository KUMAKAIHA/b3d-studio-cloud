#!/bin/bash
# After the 8-session load, children were still 9 twenty seconds later. Earlier a
# single session reaped within 15s. Watch longer and find the real reaping time,
# including the idle timeout constant.
set -u
K="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"

ssh -i "$K" -p 22022 -o StrictHostKeyChecking=no root@192.168.100.211 "bash -s" <<'REMOTE'
set -u
echo "=== the idle timeout the daemon uses ==="
docker exec b3d-cloud sh -c 'strings /usr/local/bin/b3d-agentd 2>/dev/null | grep -oE "idle[^ ]*" | head -3'
grep -n 'kIdleTimeoutMs' /opt/b3dgoal/src/agentd/src/agentd.cpp 2>/dev/null | head -2 || true

echo
echo "=== watch children for 3 minutes ==="
for t in 0 20 40 60 90 120 150 180; do
  n=$(docker exec b3d-cloud sh -c 'pgrep -c b3d-agentd' 2>/dev/null | tr -d '[:space:]')
  m=$(docker stats --no-stream --format '{{.MemUsage}}' b3d-cloud | awk -F/ '{print $1}')
  echo "  t=+${t}s  children=$n  mem=$m"
  sleep 20
done
REMOTE
