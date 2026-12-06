#!/bin/bash
# Does the new /healthz config parse, and does it actually report 503 while agentd is
# starting? Test nginx -t first, then simulate.
set -u
K="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"

ssh -i "$K" -p 22022 -o StrictHostKeyChecking=no root@192.168.100.211 "bash -s" <<'REMOTE'
set -u
T=$(cat /tmp/ghtoken)
echo "$T" | docker login ghcr.io -u KUMAKAIHA --password-stdin >/dev/null 2>&1
docker pull ghcr.io/kumakaiha/b3d-studio-cloud:latest 2>&1 | tail -1

echo
echo "=== does the config parse inside the image? ==="
docker run --rm --entrypoint sh ghcr.io/kumakaiha/b3d-studio-cloud:latest -c \
  'nginx -t 2>&1 | tail -3'

echo
echo "=== deploy ==="
PORT=8140 bash /opt/deploy-release.sh 2>&1 | tail -3

echo
echo "=== normal healthz ==="
curl -sk -w "  status=%{http_code}\n" https://127.0.0.1:8140/healthz

echo
echo "=== simulate agentd not ready: the socket check must 503 ==="
docker exec b3d-cloud sh -c 'mv /run/b3d/agentd.sock /run/b3d/agentd.sock.bak 2>/dev/null && echo "  socket hidden"'
curl -sk -w "  status=%{http_code} body=%{size_download}\n" https://127.0.0.1:8140/healthz
docker exec b3d-cloud sh -c 'mv /run/b3d/agentd.sock.bak /run/b3d/agentd.sock 2>/dev/null && echo "  socket restored"'
curl -sk -w "  after restore status=%{http_code}\n" https://127.0.0.1:8140/healthz
REMOTE
