#!/bin/bash
# Is the seed branch even entered? Reproduce the condition inside the container.
set -u
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"
S=root@192.168.100.211

ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no $S "bash -s" <<'REMOTE'
set -u
LOOK=$(ls /opt/b3d/container-agents/agents | tail -1)
echo "last session dir: $LOOK"

echo
echo "=== does the seed branch's condition hold for a NEW dir? ==="
DIR=/var/lib/b3d/agents/s999999
docker exec b3d-cloud sh -c "rm -rf $DIR; test -e $DIR && echo 'exists=yes' || echo 'exists=no (access() would pass)'"

echo
echo "=== run the exact copy command the code runs ==="
docker exec b3d-cloud sh -c "mkdir -p $DIR && cp -a /var/lib/b3d/seedprobe/. $DIR/ 2>&1; echo rc=\$?; ls $DIR 2>/dev/null | head -3"
docker exec b3d-cloud sh -c "rm -rf $DIR"

echo
echo "=== is the seed path present inside right now? ==="
docker exec b3d-cloud sh -c 'ls -d /var/lib/b3d/seed* 2>/dev/null || echo "no seed dirs in the running container"'

echo
echo "=== the running binary: does it contain the seed logic? ==="
docker exec b3d-cloud sh -c 'strings /usr/local/bin/b3d-agentd | grep -c "session %d seeded"'

echo
echo "=== when was the running image built vs the commit? ==="
docker inspect b3d-cloud --format '  image created: {{.Created}}'
docker exec b3d-cloud sh -c 'stat -c "  binary mtime: %y" /usr/local/bin/b3d-agentd'
REMOTE
