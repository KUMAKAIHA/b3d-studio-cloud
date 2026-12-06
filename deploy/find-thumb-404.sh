#!/bin/bash
# The printer picker shows empty thumbnails. Find out what the page asks for and
# whether those requests 404 - the nginx log has the answer already.
set -u
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"

ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no root@192.168.100.211 "bash -s" <<'REMOTE'
set -u
echo "=== recent 404s in the access log (last 20) ==="
docker exec b3d-cloud sh -c '
  LOG=/var/log/nginx/access.log
  [ -f "$LOG" ] || { echo "  no access log"; exit 0; }
  awk "\$9 == 404 {print \$7}" "$LOG" | sort | uniq -c | sort -rn | head -20
'

echo
echo "=== do the printer images exist anywhere? ==="
find /opt/b3d/www/resources -iname '*x1*carbon*' 2>/dev/null | head -3
find /opt/b3d/www/resources -path '*printer*' -name '*.png' 2>/dev/null | head -5

echo
echo "=== what does the picker page reference? ==="
grep -oE '"[^"]*\.png"' /opt/b3d/www/resources/web/device_page/dist/assets/index.js 2>/dev/null | head -8
REMOTE
