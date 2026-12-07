#!/bin/bash
set -u
cd "C:/Users/Admin/Documents/deepseek-harness/default-workspace"
T=$(cat .secrets/gh_token)
echo "=== which step failed ==="
curl -s -m 20 -H "Authorization: token $T" \
  "https://api.github.com/repos/KUMAKAIHA/b3d-studio-cloud/actions/runs/47714180209/jobs" \
  | tr '{' '\n' | grep -oE '"name": *"[^"]*"|"conclusion": *"[a-z]+"' | paste - - | head -12
JID=$(curl -s -m 20 -H "Authorization: token $T" \
  "https://api.github.com/repos/KUMAKAIHA/b3d-studio-cloud/actions/runs/47714180209/jobs" \
  | grep -oE '"id": [0-9]+' | head -1 | grep -oE "[0-9]+")
curl -sL -m 90 -H "Authorization: token $T" \
  "https://api.github.com/repos/KUMAKAIHA/b3d-studio-cloud/actions/jobs/$JID/logs" -o /tmp/w.log
echo "bytes=$(wc -c < /tmp/w.log 2>/dev/null || echo 0)"
echo "=== first errors ==="
grep -nE "error:|Error [0-9]|FAILED|undefined reference|##\[error\]" /tmp/w.log 2>/dev/null | sed "s/^[0-9T:.Z-]* //" | head -12