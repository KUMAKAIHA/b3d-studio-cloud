#!/bin/bash
# Are the BAMBU printer thumbnails served? The 404s in the log are third-party brands
# (Qidi, Prusa) which this instance does not care about. Confirm the ones that matter.
set -u
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"

ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no root@192.168.100.211 "bash -s" <<'REMOTE'
set -u
echo "=== 404s grouped by brand ==="
docker exec b3d-cloud sh -c '
  awk "$9 == 404 {print $7}" /var/log/nginx/access.log 2>/dev/null |
  grep -oE "system/[A-Za-z]+/" | sort | uniq -c | sort -rn | head -8
'

echo
echo "=== any 404 containing Bambu? ==="
docker exec b3d-cloud sh -c '
  awk "$9 == 404 {print $7}" /var/log/nginx/access.log 2>/dev/null |
  grep -i bambu | head -5
' || echo "  none"

echo
echo "=== guide/21 content (the bambu machine guide) ==="
ls /opt/b3d/www/resources/web/guide/21/ 2>/dev/null | head -8

echo
echo "=== a Bambu cover over HTTP ==="
for u in   "/bambu/resources/web/guide/21/1/index.html"   "/bambu/resources/images/printer_thumbnail_p1s_png.png"   "/bambu/resources/images/BambuStudio_128px.png"; do
  printf "  %-58s " "$u"
  curl -sk -o /dev/null -w "%{http_code}\n" "https://127.0.0.1:8140$u"
done
REMOTE
