#!/bin/bash
# The new code is in git and the build ran on the right sha, yet the binary lacks it.
# Check what the compiled binary actually reports, and whether build.sh rebuilds or
# reuses a stale object.
set -u
K="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"

ssh -i "$K" -p 22022 -o StrictHostKeyChecking=no root@192.168.100.211 "bash -s" <<'REMOTE'
set -u
echo "=== binary timestamp vs image build ==="
docker exec b3d-cloud sh -c 'stat -c "  binary mtime: %y" /usr/local/bin/b3d-agentd'
docker inspect b3d-cloud --format '  image created: {{.Created}}'

echo
echo "=== what the binary does contain ==="
docker exec b3d-cloud sh -c 'strings /usr/local/bin/b3d-agentd | grep -cE "session ready|is_server_connected" '

echo
echo "=== does build.sh clean first? ==="
docker exec b3d-cloud sh -c 'grep -nE "rm -f|make clean|g\+\+" /opt/b3d/build/agentd/build.sh 2>/dev/null | head -6'

echo
echo "=== is the source in the image the new one? ==="
docker exec b3d-cloud sh -c 'grep -c "session ready" /opt/b3d/build/agentd/src/agentd.cpp 2>/dev/null || echo "source not in image (multi-stage?)"'
REMOTE
