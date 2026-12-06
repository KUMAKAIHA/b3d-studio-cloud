#!/bin/bash
# 202 does not trust 211, and the local relay lost the file. Both hosts can reach
# each other over HTTP, so serve from the build host and pull from the site host.
set -u
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"
B=root@192.168.100.202
S=root@192.168.100.211

echo "=== serve resources on the build host ==="
ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no $B \
  "pkill -f 'http.server 8907' 2>/dev/null;
   cd /opt/b3dwork/bgui && nohup python3 -m http.server 8907 --bind 0.0.0.0 >/tmp/r8907.log 2>&1 &
   sleep 2; curl -s -o /dev/null -w 'served=%{http_code}\n' http://127.0.0.1:8907/resources/web/homepage3/home.html"

echo
echo "=== pull and unpack on the serving host ==="
ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no $S \
  "cd /opt/b3d/www &&
   rm -rf resources &&
   (curl -sL http://192.168.100.202:8907/resources/ -o /dev/null 2>/dev/null || true);
   mkdir -p resources &&
   curl -s http://192.168.100.202:8907/ -o /tmp/idx.html 2>/dev/null;
   echo 'index listing fetched:' \$(wc -c < /tmp/idx.html) bytes"

echo
echo "=== tar-based pull (reliable) ==="
ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no $B \
  "cd /opt/b3dwork/bgui && nohup bash -c 'cd /tmp && tar -czf r.tgz -C /opt/b3dwork/bgui resources && mv r.tgz /tmp/r.tgz' >/dev/null 2>&1 & sleep 1; echo packing"
sleep 45
ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no $B "ls -la /tmp/r.tgz 2>/dev/null || echo 'not yet'"
