#!/bin/sh
# Recreate b3d-adm with BOTH the fixed entrypoint and the new agentd bind-mounted.
# Bind mounts survive restarts; docker cp does not.
set -u
echo "=== remove and recreate ==="
docker rm -f b3d-adm >/dev/null 2>&1
docker run -d --name b3d-adm --restart unless-stopped -p 8098:8100 \
  -e B3D_HOST=192.168.100.202 -e B3D_ADMIN_USER=admin -e B3D_ADMIN_PASS=test123456 \
  -e SSL_CERT_FILE=/etc/ssl/certs/ca-certificates.crt \
  -e CURL_CA_BUNDLE=/etc/ssl/certs/ca-certificates.crt \
  -e B3D_AGENT_SEED=/var/lib/b3d/preseed \
  -v /opt/b3d/adm/www:/opt/b3d/www \
  -v /opt/b3d/adm/agents:/var/lib/b3d \
  -v /opt/b3d/adm/data:/var/lib/b3d-admin \
  -v /root/b3d-entrypoint:/usr/local/bin/b3d-entrypoint:ro \
  -v /opt/b3d/adm/b3d-agentd-new:/usr/local/bin/b3d-agentd:ro \
  b3d-admin-test >/dev/null && echo started

code=000
for i in $(seq 1 50); do sleep 2; code=$(curl -sk -o /dev/null -w '%{http_code}' https://127.0.0.1:8098/healthz 2>/dev/null); [ "$code" = "200" ] && break; done
echo "healthz -> $code"
docker ps --filter name=b3d-adm --format "{{.Names}} {{.Status}}"
echo "=== fixes ==="
docker logs b3d-adm 2>&1 | grep -E "CA bundle|sign-in seed" | head -2
docker exec b3d-adm md5sum /usr/local/bin/b3d-agentd
