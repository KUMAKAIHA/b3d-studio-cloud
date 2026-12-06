#!/bin/bash
# Prove the image can bootstrap its GUI from a URL instead of a bind mount.
# Stand up a local HTTP server holding the current bundle as site.tar.gz, then
# deploy with B3D_SITE_URL pointing at it and NO /opt/b3d/www mount.
set -u
echo "=== package the current bundle ==="
cd /opt/b3d/www
tar -czf /tmp/site.tar.gz .
ls -la /tmp/site.tar.gz

echo "=== serve it ==="
pkill -f 'http.server 8902' 2>/dev/null
cd /tmp && nohup python3 -m http.server 8902 >/tmp/srv.log 2>&1 &
sleep 2
curl -s -o /dev/null -w 'served=%{http_code} bytes=%{size_download}\n' http://127.0.0.1:8902/site.tar.gz

echo "=== deploy with SITE_URL and no www mount ==="
SITE_URL=http://127.0.0.1:8902/site.tar.gz PORT=8150 bash /opt/deploy-release.sh 2>&1 | tail -22
