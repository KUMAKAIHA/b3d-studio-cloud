#!/bin/bash
# After the rebuild, confirm :latest is a GOOD image before deploying it.
set -u
K="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"
GH="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/gh_token"
T=$(cat "$GH")

for n in $(seq 1 30); do
  S=$(curl -s -H "Authorization: token $T" "https://api.github.com/repos/KUMAKAIHA/b3d-studio-cloud/actions/workflows/docker.yml/runs?per_page=1" | grep -m1 '"status"' | grep -o '[a-z_]*"')
  case "$S" in *completed*) echo "build finished"; break;; esac
  sleep 15
done

ssh -i "$K" -p 22022 -o StrictHostKeyChecking=no root@192.168.100.211 "bash -s" <<'REMOTE'
set -u
TT=$(cat /tmp/ghtoken)
echo "$TT" | docker login ghcr.io -u KUMAKAIHA --password-stdin >/dev/null 2>&1
docker pull ghcr.io/kumakaiha/b3d-studio-cloud:latest 2>&1 | tail -1

echo
echo "=== is :latest a good image now? ==="
if docker run --rm -v /opt/b3d/tls:/etc/nginx/b3d-tls \
     --entrypoint nginx ghcr.io/kumakaiha/b3d-studio-cloud:latest -t 2>&1 | grep -q successful; then
  echo "  GOOD - :latest has a valid nginx config"
else
  echo "  STILL BAD:"
  docker run --rm -v /opt/b3d/tls:/etc/nginx/b3d-tls \
    --entrypoint nginx ghcr.io/kumakaiha/b3d-studio-cloud:latest -t 2>&1 | tail -3
fi
REMOTE
