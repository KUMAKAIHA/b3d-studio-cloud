#!/bin/bash
# Show docker run stderr, which the if-condition form was hiding.
set -u
PORT=8140
NAME=b3d-bundles
DIR=/opt/b3d/bundles
IMG=nginx:alpine
docker rm -f "$NAME" >/dev/null 2>&1
sleep 2
OUT=$(docker run -d --name "$NAME" --restart unless-stopped \
  -p "$PORT:80" \
  -v "$DIR:/usr/share/nginx/html:ro" \
  "$IMG" 2>&1)
RC=$?
echo "  rc=$RC"
echo "  output: $OUT"
echo "=== state ==="
docker ps -a --filter "name=$NAME" --format "  {{.Names}} {{.Status}}"