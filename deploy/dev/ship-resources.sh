#!/bin/bash
# Production is serving 404s for the GUI's own web pages because the bundle has no
# resources/. Get them there now; the CI fix covers future releases.
set -u
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"
SRC=root@192.168.100.202
DST=root@192.168.100.211

echo "=== pack on the build host ==="
ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no $SRC \
  "cd /opt/b3dwork/bgui && rm -f /tmp/res.tgz && tar -czf /tmp/res.tgz resources && ls -la /tmp/res.tgz"

echo "=== pull it here ==="
scp -i "$KEY" -P 22022 -o StrictHostKeyChecking=no $SRC:/tmp/res.tgz /tmp/res.tgz
ls -la /tmp/res.tgz

echo "=== push to the serving host ==="
scp -i "$KEY" -P 22022 -o StrictHostKeyChecking=no /tmp/res.tgz $DST:/tmp/res.tgz

echo "=== unpack into the site ==="
ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no $DST \
  "cd /opt/b3d/www && tar -xzf /tmp/res.tgz && du -sh resources && ls resources/web | wc -l && ls resources/web | head -6"

echo "=== the pages that were 404ing ==="
ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no $DST \
  "for p in bambu/resources/web/homepage3/home.html bambu/resources/web/login/js/login.js; do
     echo -n \"  /\$p \"; curl -sk -o /dev/null -w '%{http_code}\n' https://127.0.0.1:8140/\$p
   done"
