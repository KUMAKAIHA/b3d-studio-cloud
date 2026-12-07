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
echo "job=$JID"
curl -sL -m 90 -H "Authorization: token $T" \
  "https://api.github.com/repos/KUMAKAIHA/b3d-studio-cloud/actions/jobs/$JID/logs" -o /tmp/docker-fail.log
echo "bytes=$(wc -c < /tmp/docker-fail.log 2>/dev/null || echo 0)"
echo "=== which step failed ==="
curl -s -m 20 -H "Authorization: token $T" \
  "https://api.github.com/repos/KUMAKAIHA/b3d-studio-cloud/actions/runs/$RID/jobs" \
  | tr '{' '\n' | grep -oE '"name": *"[^"]*"|"conclusion": *"[a-z]+"' | paste - - | head -12
echo "=== errors in the log ==="
grep -nE "error|ERROR|Error|failed|cannot|No such" /tmp/docker-fail.log 2>/dev/null | tail -12