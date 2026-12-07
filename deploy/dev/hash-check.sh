#!/bin/bash
set -u
cd "C:/Users/Admin/Documents/deepseek-harness/default-workspace"
T=$(cat .secrets/gh_token)
RID=$(curl -s -m 20 -H "Authorization: token $T" \
  "https://api.github.com/repos/KUMAKAIHA/b3d-studio-cloud/actions/workflows/docker.yml/runs?per_page=1" \
  | grep -oE '"id": [0-9]+' | head -1 | grep -oE "[0-9]+")
echo "run=$RID"
JID=$(curl -s -m 20 -H "Authorization: token $T" \
  "https://api.github.com/repos/KUMAKAIHA/b3d-studio-cloud/actions/runs/$RID/jobs" \
  | grep -oE '"id": [0-9]+' | head -1 | grep -oE "[0-9]+")
curl -sL -m 90 -H "Authorization: token $T" \
  "https://api.github.com/repos/KUMAKAIHA/b3d-studio-cloud/actions/jobs/$JID/logs" -o /tmp/h.log
echo "bytes=$(wc -c < /tmp/h.log 2>/dev/null || echo 0)"
echo "=== did the hash assertion run? ==="
grep -n "repo:\|image:\|different nginx config\|nginx config valid" /tmp/h.log 2>/dev/null | sed "s/^[0-9T:.Z-]* //" | tail -8