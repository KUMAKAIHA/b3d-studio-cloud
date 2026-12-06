#!/bin/bash
# Every push rebuilds the image and every deploy pulls it. Does the host have room to
# keep doing that, or will it fail at some point with a full disk?
set -u
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"

ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no root@192.168.100.211 "bash -s" <<'REMOTE'
set -u
echo "=== disk ==="
df -h / | tail -1

echo
echo "=== docker usage ==="
docker system df

echo
echo "=== how many b3d images are kept? ==="
docker images --format '{{.Repository}}:{{.Tag}} {{.ID}} {{.CreatedSince}} {{.Size}}' | grep -i b3d | head -8

echo
echo "=== dangling/superseded ==="
docker images -f dangling=true -q | wc -l

echo
echo "=== largest dirs under /opt ==="
du -sh /opt/b3d/* /opt/b3dgoal 2>/dev/null | sort -h | tail -6

echo
echo "=== how much would a prune reclaim ==="
docker system df --format '{{.Type}}: reclaimable {{.Reclaimable}}'
REMOTE
