#!/bin/bash
set -u
K="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"
ssh -i "$K" -p 22022 -o StrictHostKeyChecking=no root@192.168.100.211 "bash -s" <<'REMOTE'
set -u
mem() { docker stats --no-stream --format '{{.MemUsage}}' b3d-cloud | awk -F/ '{print $1}'; }
kids() { docker exec b3d-cloud sh -c 'pgrep -c b3d-agentd' 2>/dev/null | tr -d '[:space:]'; }

echo "=== baseline ==="
echo "  mem=$(mem)  children=$(kids)"

echo
echo "=== 8 concurrent sessions, held 8s ==="
python3 /tmp/load8.py &
LP=$!
sleep 4
echo "  during: mem=$(mem)  children=$(kids)"
echo "  http under load:"
for i in 1 2 3; do
  curl -sk -o /dev/null -w "    / %{http_code} %{time_total}s
" https://127.0.0.1:8140/
done
wait $LP

echo
echo "=== settle 20s ==="
sleep 20
echo "  mem=$(mem)  children=$(kids)"
curl -sk -o /dev/null -w "  healthz=%{http_code}
" https://127.0.0.1:8140/healthz
REMOTE
