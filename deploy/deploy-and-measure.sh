#!/bin/bash
# Deploy the lazy-socket image and confirm one page load no longer costs two
# agentd children.
set -u
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"
S=root@192.168.100.211

ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no $S "bash -s" <<'REMOTE'
set -u
T=$(cat /tmp/ghtoken)
echo "$T" | docker login ghcr.io -u KUMAKAIHA --password-stdin >/dev/null 2>&1
docker pull ghcr.io/kumakaiha/b3d-studio-cloud:latest 2>&1 | tail -1
PORT=8140 bash /opt/deploy-release.sh 2>&1 | tail -3
echo
echo "=== schema check: the served bridge must have no eager socket() ==="
curl -sk https://127.0.0.1:8140/b3d-login-bridge.js -o /tmp/lb.js
echo -n "  eager call present (want 0): "
grep -c '^  socket();' /tmp/lb.js || true
echo -n "  lazy notice present (want 1): "
grep -c 'login bridge ready (lazy)' /tmp/lb.js || true
REMOTE
