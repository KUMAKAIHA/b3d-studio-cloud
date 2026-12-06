#!/bin/bash
# Prove the pruner cannot delete a live session, using dry-run inside the container.
set -u
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"

ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no root@192.168.100.211 "bash -s" <<'REMOTE'
set -u
echo "=== copy the script into the container ==="
docker cp /opt/prune-sessions.sh b3d-cloud:/tmp/prune.sh
docker exec b3d-cloud chmod +x /tmp/prune.sh

echo
echo "=== slots present ==="
docker exec b3d-cloud sh -c 'ls /var/lib/b3d/agents | wc -l; ls /var/lib/b3d/agents | sort | tail -1'

echo
echo "=== dry-run, cutoff 0 days (aggressive: everything idle looks stale) ==="
docker exec b3d-cloud /tmp/prune.sh 0 /var/lib/b3d/agents --dry-run 2>&1 | tail -8

echo
echo "=== dry-run, cutoff 7 days (nothing should qualify) ==="
docker exec b3d-cloud /tmp/prune.sh 7 /var/lib/b3d/agents --dry-run 2>&1 | tail -4

echo
echo "=== the safety property: highest slot is always kept ==="
docker exec b3d-cloud /tmp/prune.sh 0 /var/lib/b3d/agents --dry-run 2>&1 | grep -c 'highest slot'

echo
echo "=== nothing was actually deleted by the dry-runs ==="
docker exec b3d-cloud sh -c 'ls /var/lib/b3d/agents | wc -l'
REMOTE
