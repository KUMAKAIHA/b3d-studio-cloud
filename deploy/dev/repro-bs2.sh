#!/bin/bash
# Show the actual docker error, not a swallowed one.
set -u
PORT=8903
NAME=b3d-bundles
DIR=/opt/b3d/bundles
IMG=nginx:alpine
echo "=== state before ==="
docker ps -a --filter "name=$NAME" --format "  {{.Names}} {{.Status}}"
echo "=== rm ==="
docker rm -f "$NAME" 2>&1 | sed "s/^/  /"
echo "=== run (error shown) ==="
docker run -d --name "$NAME" --restart unless-stopped -p "$PORT:80" -v "$DIR:/usr/share/nginx/html:ro" "$IMG" 2>&1 | sed "s/^/  /"
echo "  run_rc=$?"
echo "=== state after ==="
docker ps -a --filter "name=$NAME" --format "  {{.Names}} {{.Status}}"