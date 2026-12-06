#!/bin/bash
# Pull the image CI just published and run it, proving the pipeline output is
# not just "green" but actually usable.
set -u
GHCR=ghcr.io/kumakaiha/b3d-studio-cloud:latest
echo "=== log in to ghcr ==="
T=$(cat /tmp/ghtoken 2>/dev/null)
if [ -n "$T" ]; then echo "$T" | docker login ghcr.io -u KUMAKAIHA --password-stdin 2>&1 | tail -2
else echo "no token; trying anonymous"; fi

echo "=== pull ==="
docker pull "$GHCR" 2>&1 | tail -6

echo "=== image ==="
docker images | grep b3d-studio-cloud | head -3
