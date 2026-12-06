#!/bin/bash
# Did the readiness fix actually remove the cold-start timeout?
# Restart the app and make the FIRST cloud call immediately - that is the case that used
# to return "". If ready now means ready, it should answer on the first try.
set -u
K="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"

ssh -i "$K" -p 22022 -o StrictHostKeyChecking=no root@192.168.100.211 "bash -s" <<'REMOTE'
set -u
T=$(cat /tmp/ghtoken)
echo "$T" | docker login ghcr.io -u KUMAKAIHA --password-stdin >/dev/null 2>&1
docker pull ghcr.io/kumakaiha/b3d-studio-cloud:latest 2>&1 | tail -1

echo
echo "=== restart, then call IMMEDIATELY (the old failure case) ==="
docker restart b3d-cloud >/dev/null
for i in $(seq 1 60); do
  c=$(curl -sk -o /dev/null -w '%{http_code}' https://127.0.0.1:8140/healthz 2>/dev/null || echo 000)
  [ "$c" = "200" ] && { echo "  healthy after ${i}s"; break; }
  sleep 1
done

docker cp /tmp/probe-cloud.js b3d-cloud:/tmp/p.js 2>/dev/null || true
echo "  first call:"
docker exec b3d-cloud node /tmp/p.js 2>&1 | head -4

echo
echo "=== the ready log line should show the settled state ==="
docker exec b3d-cloud sh -c 'grep -i "session ready" /opt/b3d/log/agentd.log 2>/dev/null | tail -2' || echo "  (no such line)"

echo
echo "=== second call, for comparison ==="
docker exec b3d-cloud node /tmp/p.js 2>&1 | head -4
REMOTE
