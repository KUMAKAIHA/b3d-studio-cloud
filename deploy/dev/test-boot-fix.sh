#!/bin/bash
# Does the boot-time page fix actually run and fill the path?
# Delete the directory, restart, and see whether it comes back.
set -u
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"
S=root@192.168.100.211

ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no $S "bash -s" <<'REMOTE'
set -u
T=$(cat /tmp/ghtoken)
echo "$T" | docker login ghcr.io -u KUMAKAIHA --password-stdin >/dev/null 2>&1
docker pull ghcr.io/kumakaiha/b3d-studio-cloud:latest 2>&1 | tail -1

echo "=== remove the filled directory to simulate a fresh bundle ==="
rm -rf /opt/b3d/www/resources/web/homepage/js
ls -d /opt/b3d/www/resources/web/homepage/js 2>/dev/null || echo "  removed"

echo
echo "=== restart with the new image ==="
PORT=8140 bash /opt/deploy-release.sh 2>&1 | tail -3

sleep 2
echo
echo "=== did the boot script recreate it? ==="
docker logs b3d-cloud 2>&1 | grep -i 'page refs' || echo "  (no page-refs line)"
ls /opt/b3d/www/resources/web/homepage/js/ 2>/dev/null | sed 's/^/    /' || echo "  STILL MISSING"

echo
echo "=== the device page deps over HTTP ==="
for f in jquery-3.6.0.min.js json2.js globalapi.js home.js; do
  printf "  %-28s " "$f"
  curl -sk -o /dev/null -w "%{http_code}\n" "https://127.0.0.1:8140/bambu/resources/web/homepage/js/$f"
done

echo
echo "=== the script is in the image? ==="
docker exec b3d-cloud sh -c 'ls -la /usr/local/bin/b3d-fix-site-refs.sh 2>/dev/null || echo "  NOT IN IMAGE"'
REMOTE
