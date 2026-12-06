#!/bin/bash
# Deploy the revert, then run the probe I failed to run last time: a command sent
# immediately after connecting. That is the case the 10s poll broke.
set -u
K="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"
GH="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/gh_token"
T=$(cat "$GH")

for n in $(seq 1 40); do
  S=$(curl -s -H "Authorization: token $T" "https://api.github.com/repos/KUMAKAIHA/b3d-studio-cloud/actions/workflows/docker.yml/runs?per_page=1" | grep -m1 '"status"' | grep -o '[a-z_]*"')
  case "$S" in *completed*) echo "build finished"; break;; esac
  sleep 15
done

ssh -i "$K" -p 22022 -o StrictHostKeyChecking=no root@192.168.100.211 "bash -s" <<'REMOTE'
set -u
T=$(cat /tmp/ghtoken)
echo "$T" | docker login ghcr.io -u KUMAKAIHA --password-stdin >/dev/null 2>&1
docker pull ghcr.io/kumakaiha/b3d-studio-cloud:latest 2>&1 | tail -1
PORT=8140 bash /opt/deploy-release.sh 2>&1 | tail -3

echo
echo "=== restart, then IMMEDIATELY send a command (the case the poll broke) ==="
docker restart b3d-cloud >/dev/null
for m in $(seq 1 40); do
  c=$(curl -sk -o /dev/null -w "%{http_code}" https://127.0.0.1:8140/healthz 2>/dev/null || echo 000)
  [ "$c" = "200" ] && { echo "  healthy after $m seconds"; break; }
  sleep 1
done

docker cp /tmp/probe-cloud.js b3d-cloud:/tmp/p.js 2>/dev/null
echo "  first call: "
docker exec b3d-cloud node /tmp/p.js 2>&1 | head -4

echo "  second call:"
docker exec b3d-cloud node /tmp/p.js 2>&1 | head -4

echo
echo "=== ready log lines ==="
docker exec b3d-cloud sh -c 'grep -i "session ready" /opt/b3d/log/agentd.log 2>/dev/null | tail -2' || echo "  none"
REMOTE