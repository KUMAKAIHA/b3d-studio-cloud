#!/bin/bash
# Prove the reaper actually deletes agent session directories. Without this the
# cleanup is only a promise in a config field.
set -u
B=https://127.0.0.1:8098
C=/tmp/ck2.txt

curl -sk -m 20 -c $C -o /dev/null -d "user=admin&pass=test123456" "$B/admin/login"

echo "=== make three old session dirs the way agentd would ==="
docker exec b3d-adm sh -c 'for n in s900001 s900002 s900003; do mkdir -p /var/lib/b3d/agents/$n; echo token > /var/lib/b3d/agents/$n/BambuNetworkEngine.conf; done'
docker exec b3d-adm sh -c 'mkdir -p /var/lib/b3d/agents/s900004'   # a fresh one, must survive
echo -n "  before: "
docker exec b3d-adm sh -c "ls /var/lib/b3d/agents | grep -c s900"

echo "=== age them past the retention window ==="
docker exec b3d-adm sh -c 'touch -d "3 days ago" /var/lib/b3d/agents/s900001 /var/lib/b3d/agents/s900002 /var/lib/b3d/agents/s900003'

echo "=== set retention to 24h and reap ==="
curl -sk -m 20 -b $C -o /dev/null -X POST -H "content-type: application/json" -d '{"agentDirHours":24}' "$B/admin/api/state"
curl -sk -m 30 -b $C -X POST "$B/admin/api/reap"
echo

echo -n "  after: "
docker exec b3d-adm sh -c "ls /var/lib/b3d/agents | grep -c s900"
echo "  survivors:"
docker exec b3d-adm sh -c "ls /var/lib/b3d/agents | grep s900 || echo none" | sed "s/^/    /"

echo
echo "=== an expired account is removed too ==="
curl -sk -m 20 -b $C -o /dev/null -X POST -H "content-type: application/json" -d '{"user":"temp1","pass":"temp123456"}' "$B/admin/api/user"
curl -sk -m 20 -b $C -o /dev/null -X POST -H "content-type: application/json" -d '{"accountDays":0}' "$B/admin/api/state"
echo -n "  accounts before: "
curl -sk -m 20 -b $C "$B/admin/api/state" | grep -o '"user":"[a-z0-9]*"' | wc -l