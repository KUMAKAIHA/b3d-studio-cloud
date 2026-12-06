#!/bin/bash
set -u
cd "C:/Users/Admin/Documents/deepseek-harness/default-workspace"
T=$(cat .secrets/gh_token)
KEY=./.secrets/forxshell

# get the job id for the whole run
JID=$(curl -s -m 30 -H "Authorization: token $T" \
  "https://api.github.com/repos/KUMAKAIHA/b3d-studio-cloud/actions/runs/47706049726/jobs" \
  | grep -oE '"id": [0-9]+' | head -1 | grep -oE "[0-9]+")
echo "job id: $JID"

curl -sL -m 90 -H "Authorization: token $T" \
  "https://api.github.com/repos/KUMAKAIHA/b3d-studio-cloud/actions/jobs/$JID/logs" -o /tmp/full.log
echo "log bytes: $(wc -c < /tmp/full.log 2>/dev/null || echo 0)"

echo "=== package step region ==="
grep -n "Package the site" /tmp/full.log | head -2
echo "=== errors after it ==="
awk "/Package the site/,0" /tmp/full.log 2>/dev/null | grep -nE "ERROR|cannot|No such|not found|exit" | head -12