#!/bin/bash
set -u
cd "C:/Users/Admin/Documents/deepseek-harness/default-workspace"
K=./.secrets/forxshell
URL="https://github.com/KUMAKAIHA/b3d-studio-cloud/releases/download/wasm-20261207-023206-061f2bc/site.tar.gz"

ssh -i "$K" -p 22022 -o StrictHostKeyChecking=no root@192.168.100.211 "bash -s" <<REMOTE
set -u
T=$(cat /tmp/ghtoken)
echo "=== download the release asset ==="
curl -sL -H "Authorization: token $T" -o /tmp/new.tar.gz "$URL"
ls -la /tmp/new.tar.gz | awk '{print "  bytes:", $5}'

echo
echo "=== ACCEPTANCE ==="
bash /opt/accept-release.sh /tmp/new.tar.gz 2>&1 | tail -22
echo "  real_rc=$?"
REMOTE