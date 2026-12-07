#!/bin/sh
set -u
echo "=== swap binary while nothing is running: stop container, start with entrypoint replacing it ==="
docker stop b3d-adm >/dev/null 2>&1
echo "container stopped"
# With the container stopped, docker cp still works against its filesystem.
docker cp b3d-adm:/usr/local/bin/b3d-agentd.next /tmp/next-from-container 2>&1 || echo "(extract failed)"
docker start b3d-adm >/dev/null 2>&1
sleep 8
echo "=== now the container is up and agentd holds the OLD inode; rename replaces the path atomically ==="
docker exec b3d-adm sh -c 'ls -la /usr/local/bin/b3d-agentd.next && mv -f /usr/local/bin/b3d-agentd.next /usr/local/bin/b3d-agentd && echo MV-OK && md5sum /usr/local/bin/b3d-agentd'
echo "=== restart so the new inode is executed ==="
docker restart b3d-adm >/dev/null 2>&1
for i in $(seq 1 40); do sleep 2; code=$(curl -sk -o /dev/null -w '%{http_code}' https://127.0.0.1:8098/healthz 2>/dev/null); [ "$code" = "200" ] && break; done
echo "healthz -> $code"
docker exec b3d-adm sh -c 'md5sum /usr/local/bin/b3d-agentd; ps aux | grep "[b]3d-agentd " | head -1'
docker ps --filter name=b3d-adm --format "{{.Names}} {{.Status}}"
