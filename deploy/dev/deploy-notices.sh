#!/bin/bash
# Deploy the image with the login notices and check the served file.
set -u
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"
S=root@192.168.100.211

ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no $S "bash -s" <<'REMOTE'
set -u
T=$(cat /tmp/ghtoken)
echo "$T" | docker login ghcr.io -u KUMAKAIHA --password-stdin >/dev/null 2>&1
docker pull ghcr.io/kumakaiha/b3d-studio-cloud:latest 2>&1 | tail -1
PORT=8140 bash /opt/deploy-release.sh 2>&1 | tail -4

echo
echo "=== served bridge contains notices ==="
curl -sk https://127.0.0.1:8140/b3d-login-bridge.js -o /tmp/br.js
echo "  b3d-notice refs: $(grep -c b3d-notice /tmp/br.js)"
echo "  has Chinese popup msg: $(grep -c "登录窗口" /tmp/br.js)"
echo "  has Chinese success msg: $(grep -c "已登录拓竹云" /tmp/br.js)"

echo
echo "=== app health ==="
for p in / /bambustudio.wasm /cloud-login/status /healthz; do
  printf "  %s " "$p"; curl -sk -o /dev/null -w "%{http_code}\n" "https://127.0.0.1:8140$p"
done
printf "  /nothing-xyz "; curl -sk -o /dev/null -w "%{http_code}\n" https://127.0.0.1:8140/nothing-xyz
REMOTE