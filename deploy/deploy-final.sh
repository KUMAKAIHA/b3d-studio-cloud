#!/bin/bash
# Deploy the image with the nginx 404 fix, keep the shipped resources and the
# bambu/ alias, then verify that missing files really 404 while real pages serve.
set -u
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"
S=root@192.168.100.211

ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no $S '
set -u
T=$(cat /tmp/ghtoken); echo "$T" | docker login ghcr.io -u KUMAKAIHA --password-stdin >/dev/null 2>&1
docker pull ghcr.io/kumakaiha/b3d-studio-cloud:latest 2>&1 | tail -1

echo "=== ensure resources + bambu alias survive the redeploy ==="
ls -d /opt/b3d/www/resources >/dev/null 2>&1 || echo "MISSING resources"
[ -L /opt/b3d/www/bambu/resources ] || { mkdir -p /opt/b3d/www/bambu && ln -sfn ../resources /opt/b3d/www/bambu/resources; echo "alias recreated"; }

PORT=8140 bash /opt/deploy-release.sh 2>&1 | tail -5

sleep 2
echo
echo "=== 1. real pages ==="
for p in bambu/resources/web/homepage3/home.html bambu/resources/web/login/js/login.js; do
  echo -n "  /$p "; curl -sk -o /dev/null -w "%{http_code} %{size_download}\n" "https://127.0.0.1:8140/$p"
done

echo "=== 2. missing file must NOT return the app shell ==="
echo -n "  /nothing-xyz "; curl -sk -o /dev/null -w "%{http_code} %{size_download}\n" https://127.0.0.1:8140/nothing-xyz

echo "=== 3. app still loads ==="
for p in / /bambustudio.wasm /cloud-login/status /healthz; do
  echo -n "  $p "; curl -sk -o /dev/null -w "%{http_code}\n" "https://127.0.0.1:8140$p"
done
'
