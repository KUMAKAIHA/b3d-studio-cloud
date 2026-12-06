#!/bin/bash
# Resume the build on 202 using its existing 210/226 GUI objects.
# The point is to get a bundle without waiting for a 4-core CI run that may time out.
set -u
K="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"

ssh -i "$K" -p 22022 -o StrictHostKeyChecking=no root@192.168.100.202 "bash -s" <<'REMOTE'
set -u
echo "=== what command does build.sh use for the final link? ==="
grep -nE 'cmake --build|make -j|ninja' /opt/slicers.wasm/build.sh 2>/dev/null | head -5
echo
echo "=== is build.sh present and executable? ==="
ls -la /opt/slicers.wasm/build.sh 2>/dev/null
echo
echo "=== the emsdk image to use ==="
docker images --format '{{.Repository}}:{{.Tag}}' | grep -i emsdk | head -3
REMOTE
