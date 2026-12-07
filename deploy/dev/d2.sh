#!/bin/bash
set -u
cd "C:/Users/Admin/Documents/deepseek-harness/default-workspace"
T=$(cat .secrets/gh_token)
TID=$(curl -s -m 20 -H "Authorization: token $T" \
  "https://api.github.com/repos/KUMAKAIHA/b3d-studio-cloud/actions/workflows/docker.yml/runs?per_page=1" \
  | grep -oE '"id": [0-9]+' | head -1 | grep -oE "[0-9]+")
echo "run=$TID"
JID=$(curl -s -m 20 -H "Authorization: token $T" \
  "https://api.github.com/repos/KUMAKAIHA/b3d-studio-cloud/actions/runs/$TID/jobs" \
  | grep -oE '"id": [0-9]+' | head -1 | grep -oE "[0-9]+")
curl -sL -m 90 -H "Authorization: token $T" \
  "https://api.github.com/repos/KUMAKAIHA/b3d-studio-cloud/actions/jobs/$JID/logs" -o /tmp/d2.log
echo "bytes=$(wc -c < /tmp/d2.log 2>/dev/null || echo 0)"
echo "=== smoke test region ==="
grep -n "bundle server up\|bundle server failed\|healthz OK\|site.tar.gz\|FATAL\|refusing to serve" /tmp/d2.log 2>/dev/null | sed "s/^[0-9T:.Z-]* //" | tail -12
echo "=== errors ==="
grep -nE "##\[error\]|exit code|error:" /tmp/d2.log 2>/dev/null | sed "s/^[0-9T:.Z-]* //" | tail -8