#!/bin/bash
# The http.server was started with cwd /opt/b3dwork/bgui, so /tmp/r.tgz was not in
# its document root. Put the tarball inside that root, then pull.
set -u
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"
B=root@192.168.100.202
S=root@192.168.100.211

echo "=== place the tarball in the served directory ==="
ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no $B \
  "cp -f /tmp/r.tgz /opt/b3dwork/bgui/r.tgz && ls -la /opt/b3dwork/bgui/r.tgz &&
   curl -s -o /dev/null -w 'self-check=%{http_code} bytes=%{size_download}\n' http://127.0.0.1:8907/r.tgz"

echo
echo "=== pull from 211 ==="
ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no $S '
set -u
cd /opt/b3d/www
curl -sL http://192.168.100.202:8907/r.tgz -o /tmp/r.tgz
ls -la /tmp/r.tgz
rm -rf resources
tar -xzf /tmp/r.tgz
du -sh resources
echo "web pages: $(ls resources/web | wc -l)"
ls -la resources/web/homepage3/home.html 2>/dev/null || echo "homepage3 MISSING"
ls -la resources/web/login/js/login.js 2>/dev/null || echo "login.js MISSING"
'

echo
echo "=== clean up the served copy ==="
ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no $B "rm -f /opt/b3dwork/bgui/r.tgz"
