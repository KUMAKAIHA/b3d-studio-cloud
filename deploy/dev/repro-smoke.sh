#!/bin/bash
# Reproduce the CI smoke test exactly, on this host, where I can see the container.
set -u
cd "C:/Users/Admin/Documents/deepseek-harness/default-workspace"
K=./.secrets/forxshell

ssh -i "$K" -p 22022 -o StrictHostKeyChecking=no root@192.168.100.211 "bash -s" <<'REMOTE'
set -u
rm -rf /tmp/sm && mkdir -p /tmp/sm
printf "<!doctype html><title>b3d</title><p>smoke</p>" > /tmp/sm/index.html
head -c 1024 /dev/urandom > /tmp/sm/bambustudio.wasm
head -c 64 /dev/urandom > /tmp/sm/bambustudio.data
printf "// smoke" > /tmp/sm/bambustudio.js
tar -czf /tmp/sm.tar.gz -C /tmp/sm .
pkill -f "http.server 8977" 2>/dev/null || true
sleep 1
(cd /tmp && nohup python3 -m http.server 8977 >/tmp/http.log 2>&1 &)
sleep 2
curl -fsS -o /dev/null http://127.0.0.1:8977/sm.tar.gz && echo "bundle served"

echo
echo "=== run the image the same way CI does ==="
docker rm -f b3d-smoke >/dev/null 2>&1
IMG=$(docker images --format "{{.Repository}}:{{.Tag}}" | grep b3d-studio-cloud | head -1)
echo "  image: $IMG"
docker run -d --name b3d-smoke -p 8199:8100 -e B3D_SITE_URL=http://127.0.0.1:8977/sm.tar.gz "$IMG" >/dev/null

for i in $(seq 1 40); do
  c=$(curl -sk -o /dev/null -w "%{http_code}" https://127.0.0.1:8199/healthz 2>/dev/null || echo 000)
  if [ "$c" = "200" ]; then echo "  healthz 200 after ${i}s"; break; fi
  sleep 1
done

echo
echo "=== container state and logs ==="
docker ps -a --filter name=b3d-smoke --format "  {{.Status}}"
docker logs b3d-smoke 2>&1 | tail -14
echo
echo "=== cleanup ==="
docker rm -f b3d-smoke >/dev/null 2>&1
pkill -f "http.server 8977" 2>/dev/null || true
REMOTE