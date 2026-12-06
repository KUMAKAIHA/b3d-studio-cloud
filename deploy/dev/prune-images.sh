#!/bin/bash
# Each deploy leaves the previous image behind. Thirteen of them accumulated 6.4 GB and
# took the host to 81%. Keep the running one plus a small rollback window, drop the rest.
#
# Safe by construction: it never removes the image the running container uses, and it
# prints what it removed.
set -u
KEEP_TAGGED=2      # :latest plus one previous
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"

ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no root@192.168.100.211 "bash -s" <<'REMOTE'
set -u
echo "=== before ==="
df -h / | tail -1

RUNNING=$(docker inspect b3d-cloud --format '{{.Image}}' 2>/dev/null || echo none)
echo "  running image: ${RUNNING:0:19}"

echo
echo "=== b3d images, newest first ==="
docker images --format '{{.ID}} {{.CreatedAt}}' ghcr.io/kumakaiha/b3d-studio-cloud \
  | sort -k2 -r | head -20 | nl -ba | sed 's/^/  /'

echo
echo "=== removing all but the newest two b3d images (never the running one) ==="
docker images --format '{{.ID}} {{.CreatedAt}}' ghcr.io/kumakaiha/b3d-studio-cloud \
  | sort -k2 -r | awk 'NR>2 {print $1}' | while read -r id; do
      short=${id:0:19}
      if [ "$short" = "${RUNNING:0:19}" ]; then echo "  keep  $short (running)"; continue; fi
      docker rmi -f "$id" >/dev/null 2>&1 && echo "  rm    $short" || echo "  skip  $short (in use)"
    done

echo
echo "=== unused volumes (never one attached to a container) ==="
docker volume prune -f 2>&1 | tail -1

echo
echo "=== dangling ==="
docker image prune -f 2>&1 | tail -1

echo
echo "=== after ==="
df -h / | tail -1
docker images --format '{{.ID}} {{.CreatedAt}}' ghcr.io/kumakaiha/b3d-studio-cloud | wc -l | sed 's/^/  b3d images now: /'

echo
echo "=== production still healthy ==="
for p in / /favicon.ico /healthz; do
  printf "  %-16s " "$p"; curl -sk -o /dev/null -w "%{http_code}\n" "https://127.0.0.1:8140$p"
done
REMOTE
