#!/bin/bash
# Deploy the wait-for-connection fix and re-run the two-tab probe.
set -u
cd "C:/Users/Admin/Documents/deepseek-harness/default-workspace"
K=./.secrets/forxshell
T=$(cat .secrets/gh_token)

echo "=== wait for the docker image with the fix ==="
for n in $(seq 1 30); do
  S=$(curl -s -m 20 -H "Authorization: token $T" "https://api.github.com/repos/KUMAKAIHA/b3d-studio-cloud/actions/workflows/docker.yml/runs?per_page=1" | grep -m1 '"status"' | grep -o '[a-z_]*"')
  case "$S" in *completed*) echo "done"; break;; esac
  sleep 15
done

ssh -i "$K" -p 22022 -o StrictHostKeyChecking=no root@192.168.100.211 "bash -s" <<'REMOTE'
set -u
TT=$(cat /tmp/ghtoken)
echo "$TT" | docker login ghcr.io -u KUMAKAIHA --password-stdin >/dev/null 2>&1
docker pull ghcr.io/kumakaiha/b3d-studio-cloud:latest 2>&1 | tail -1
PORT=8140 bash /opt/deploy-release.sh 2>&1 | tail -2
echo "=== served bridge has the wait? ==="
curl -sk https://127.0.0.1:8140/b3d-login-bridge.js | grep -c "different things and should not look alike"
REMOTE