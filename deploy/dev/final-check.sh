#!/bin/bash
set -u
K="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"
ssh -i "$K" -p 22022 -o StrictHostKeyChecking=no root@192.168.100.211 "bash -s" <<'REMOTE'
set -u
docker exec b3d-cloud sh -c 'strings /usr/local/bin/b3d-agentd > /tmp/s.txt'
echo "=== session ready occurrences ==="
docker exec b3d-cloud sh -c 'grep -c "session ready" /tmp/s.txt'
echo "=== restart ==="
docker restart b3d-cloud >/dev/null
for n in $(seq 1 40); do
  c=$(curl -sk -o /dev/null -w "%{http_code}" https://127.0.0.1:8140/healthz 2>/dev/null || echo 000)
  [ "$c" = "200" ] && { echo "  healthy after $n seconds"; break; }
  sleep 1
done
sleep 4
echo "=== ready lines in the log ==="
docker exec b3d-cloud sh -c 'grep -i "session ready" /opt/b3d/log/agentd.log 2>/dev/null | tail -3' || echo "  none"
REMOTE