#!/bin/bash
# Prove the acceptance rejects a stock-like bundle and accepts a patched-looking one.
# Build two synthetic bundles and run accept-release.sh on each.
set -u
cd "C:/Users/Admin/Documents/deepseek-harness/default-workspace"
K=./.secrets/forxshell

ssh -i "$K" -p 22022 -o StrictHostKeyChecking=no root@192.168.100.211 "bash -s" <<'REMOTE'
set -u
rm -rf /tmp/neg /tmp/pos
mkdir -p /tmp/neg /tmp/pos

# --- negative: no cloud symbols anywhere ---
printf "<!doctype html><p>x</p>" > /tmp/neg/index.html
printf "console.log(1);" > /tmp/neg/bambustudio.js
printf "STOCKDATA" > /tmp/neg/bambustudio.data
head -c 4096 /dev/urandom > /tmp/neg/bambustudio.wasm
tar -czf /tmp/neg.tar.gz -C /tmp/neg .

# --- positive-looking: the three strings the checks look for ---
printf "<!doctype html><p>x</p>" > /tmp/pos/index.html
printf "var B3DCloud = {}; var u = \"/cloud\";" > /tmp/pos/bambustudio.js
printf "POSDATA" > /tmp/pos/bambustudio.data
{ printf "b3d_cloud_dummy_b3d_cloud_dummy"; head -c 4096 /dev/urandom; } > /tmp/pos/bambustudio.wasm
tar -czf /tmp/pos.tar.gz -C /tmp/pos .

echo "=== negative bundle (stock-like) ==="
bash /opt/accept-release.sh /tmp/neg.tar.gz 2>&1 | tail -8
echo "  exit=$?"

echo
echo "=== positive bundle (patched-looking) ==="
bash /opt/accept-release.sh /tmp/pos.tar.gz 2>&1 | tail -8
echo "  exit=$?"
REMOTE