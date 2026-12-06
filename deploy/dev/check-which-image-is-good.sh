#!/bin/bash
# Which of the local images has a valid nginx config? Pick the newest good one and make
# sure production runs it - the "latest" tag currently points at the broken build.
set -u
K="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"

ssh -i "$K" -p 22022 -o StrictHostKeyChecking=no root@192.168.100.211 "bash -s" <<'REMOTE'
set -u
echo "=== test each local b3d image's nginx config ==="
for id in $(docker images --format '{{.ID}}' ghcr.io/kumakaiha/b3d-studio-cloud | head -5); do
  if docker run --rm -v /opt/b3d/container-agents:/var/lib/b3d \
       -v /opt/b3d/tls:/etc/nginx/b3d-tls --entrypoint nginx "$id" -t 2>&1 \
       | grep -q 'test is successful'; then
    echo "  GOOD  ${id:0:19}"
  else
    echo "  BAD   ${id:0:19}"
  fi
done

echo
echo "=== what is running ==="
docker inspect b3d-cloud --format '  {{.Image}}'
REMOTE
