#!/bin/bash
# Reproduce the CI smoke test on the host exactly as written, against the current image,
# to find which of the three new checks failed.
set -u
K="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"
ssh -i "$K" -p 22022 -o StrictHostKeyChecking=no root@192.168.100.211 "bash -s" <<'REMOTE'
set -u
TT=$(cat /tmp/ghtoken)
echo "$TT" | docker login ghcr.io -u KUMAKAIHA --password-stdin >/dev/null 2>&1
IMG=ghcr.io/kumakaiha/b3d-studio-cloud:latest

echo "=== start a throwaway container like CI does ==="
docker rm -f b3d-smoke >/dev/null 2>&1
docker run -d --name b3d-smoke -p 8197:8100 -v /opt/b3d/tls:/etc/nginx/b3d-tls "$IMG" >/dev/null
for i in $(seq 1 40); do
  c=$(curl -sk -o /dev/null -w "%{http_code}" https://127.0.0.1:8197/healthz 2>/dev/null || echo 000)
  [ "$c" = "200" ] && { echo "  healthz 200 after $i s"; break; }
  sleep 1
done

echo
echo "=== check 1: nginx -t ==="
docker exec b3d-smoke nginx -t 2>&1 | tail -2
echo "  rc=$?"

echo
echo "=== check 2: state stays running for 20s ==="
for i in $(seq 1 20); do
  st=$(docker inspect b3d-smoke --format "{{.State.Status}}" 2>/dev/null || echo gone)
  [ "$st" = "running" ] || { echo "  FAILED at $i: state=$st"; break; }
  sleep 1
done
echo "  final state: $(docker inspect b3d-smoke --format "{{.State.Status}}")"

echo
echo "=== check 3: the three endpoints ==="
for p in / /bambustudio.wasm /cloud-login/status; do
  code=$(curl -sk -o /dev/null -w "%{http_code}" "https://127.0.0.1:8197$p")
  echo "  $p -> $code"
done

docker rm -f b3d-smoke >/dev/null 2>&1
REMOTE