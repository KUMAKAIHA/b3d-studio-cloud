#!/bin/bash
# 211 is at 76% disk and the b3d rebuild loop leaves a dangling image per push
# (each ~495 MB). Keep only what the running container uses.
set -u
echo "=== before ==="
df -h / | tail -1
docker images | grep -c 'b3d-studio-cloud' || true

echo "=== remove the locally-built test image (superseded by ghcr) ==="
docker rmi b3d-studio-cloud:test 2>&1 | tail -2

echo "=== remove dangling ghcr layers from earlier pushes ==="
docker image prune -f 2>&1 | tail -2

echo "=== remove build cache ==="
docker builder prune -f 2>&1 | tail -2

echo "=== after ==="
df -h / | tail -1
docker images | grep 'b3d-studio-cloud' | head -3

echo "=== container still healthy? ==="
docker ps --filter name=b3d-cloud --format '{{.Names}} {{.Status}}'
curl -sk -o /dev/null -w 'health=%{http_code}\n' https://127.0.0.1:8140/healthz
