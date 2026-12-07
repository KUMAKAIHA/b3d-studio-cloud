#!/bin/sh
# Deploy the verified site bundle + the fixed entrypoint into the 202 test container.
# Deliberately does NOT pull from ghcr.io (it timed out); the two things the image
# would have contributed are the entrypoint and agentd, both built from source here.
set -u
SHA=5182d0cd868829c0c0c7d2152541603e1840e2af
REL=wasm-20261207-185416-1930b89

echo "=== 1. stage the new site bundle on the host ==="
rm -rf /opt/b3d/adm/www.new && mkdir -p /opt/b3d/adm/www.new
tar -xzf /tmp/site-new.tar.gz -C /opt/b3d/adm/www.new
echo "staged: $(ls /opt/b3d/adm/www.new | tr '\n' ' ')"
echo "helper-downloads: $(grep -c helper-downloads /opt/b3d/adm/www.new/bambustudio.js 2>/dev/null || echo 0)"

echo "=== 2. install the fixed entrypoint (CA bundle + preseed) ==="
docker cp b3d-adm:/usr/local/bin/b3d-entrypoint /root/entrypoint.bak 2>/dev/null && echo "backed up old entrypoint"
# The entrypoint in the container is the one from the old image; replace it with the
# version from this commit, which is what 5182d0c shipped.
if [ -f /root/b3d-entrypoint ]; then
  docker cp /root/b3d-entrypoint b3d-adm:/usr/local/bin/b3d-entrypoint
  docker exec b3d-adm chmod 755 /usr/local/bin/b3d-entrypoint
  echo "entrypoint installed"
fi

echo "=== 3. swap the site bundle in ==="
docker stop b3d-adm >/dev/null 2>&1
mv /opt/b3d/adm/www /opt/b3d/adm/www.old
mv /opt/b3d/adm/www.new /opt/b3d/adm/www
docker start b3d-adm >/dev/null 2>&1
for i in $(seq 1 40); do sleep 2; code=$(curl -sk -o /dev/null -w '%{http_code}' https://127.0.0.1:8098/healthz 2>/dev/null); [ "$code" = "200" ] && break; done
echo "healthz -> $code"
docker ps --filter name=b3d-adm --format "{{.Names}} {{.Status}}"
