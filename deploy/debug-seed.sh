#!/bin/bash
# Why did the seed not apply? Check what the agent actually sees.
set -u
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"
S=root@192.168.100.211

ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no $S "bash -s" <<'REMOTE'
set -u
SEED=/opt/b3d/container-agents/seeddbg
rm -rf "$SEED"; mkdir -p "$SEED"
echo "MARK" > "$SEED/MARK.txt"

docker rm -f b3d-dbg >/dev/null 2>&1
docker run -d --name b3d-dbg -p 8150:8100 \
  -v /opt/b3d/container-agents:/var/lib/b3d \
  -v /opt/b3d/tls:/etc/nginx/b3d-tls \
  -e B3D_HOST=192.168.100.211 \
  -e B3D_AGENT_SEED=/var/lib/b3d/seeddbg \
  ghcr.io/kumakaiha/b3d-studio-cloud:latest >/dev/null
sleep 8

echo "=== does the agent process see the variable? ==="
docker exec b3d-dbg sh -c 'PID=$(pgrep -f b3d-agentd | head -1); echo "pid=$PID"; tr "\0" "\n" < /proc/$PID/environ 2>/dev/null | grep -i SEED || echo "  NO SEED IN ENVIRON"'

echo
echo "=== is the seed path visible inside? ==="
docker exec b3d-dbg sh -c 'ls -la /var/lib/b3d/seeddbg 2>&1 | head -3'

echo
echo "=== what does a session dir look like a moment after a connect? ==="
docker exec b3d-dbg sh -c 'ls -la /var/lib/b3d/agents 2>/dev/null | head -5'

echo
echo "=== entrypoint log ==="
docker logs b3d-dbg 2>&1 | head -14

docker rm -f b3d-dbg >/dev/null 2>&1
rm -rf "$SEED"
REMOTE
