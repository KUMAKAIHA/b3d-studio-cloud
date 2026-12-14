#!/bin/sh
# Deploy the patched login bridge. Two copies must be written, and one of them explains why:
# the entrypoint runs `cp -f /usr/local/share/b3d-login-bridge.js /opt/b3d/www/...` on every start, so
# editing only the www copy gets silently overwritten at the next restart. /usr/local/share is the source
# of truth inside the container and comes from the image; the repo copy feeds the image.
set -u
C=b3d-adm
SRC=/tmp/bridge-pw.js

echo '=== 1. 备份两份 ==='
docker exec $C sh -c 'cp -a /opt/b3d/www/b3d-login-bridge.js /opt/b3d/www/b3d-login-bridge.js.bak-pw && cp -a /usr/local/share/b3d-login-bridge.js /usr/local/share/b3d-login-bridge.js.bak-pw && echo "  backups made"'
docker exec $C sh -c 'md5sum /opt/b3d/www/b3d-login-bridge.js | cut -d" " -f1' | sed 's/^/  before md5: /'

echo '=== 2. 写入两份 ==='
docker cp "$SRC" $C:/opt/b3d/www/b3d-login-bridge.js || { echo '  cp1 FAILED'; exit 1; }
docker cp "$SRC" $C:/usr/local/share/b3d-login-bridge.js || { echo '  cp2 FAILED'; exit 1; }
echo -n '  www md5:   '; docker exec $C sh -c 'md5sum /opt/b3d/www/b3d-login-bridge.js | cut -d" " -f1'
echo -n '  share md5: '; docker exec $C sh -c 'md5sum /usr/local/share/b3d-login-bridge.js | cut -d" " -f1'

echo '=== 3. 权限（www 由 nginx 读，需可读）===' 
docker exec $C sh -c 'chmod 644 /opt/b3d/www/b3d-login-bridge.js /usr/local/share/b3d-login-bridge.js && ls -la /opt/b3d/www/b3d-login-bridge.js'

echo '=== 4. 通过 nginx 取回，确认服务端返回的是新文件 ==='
echo -n '  served bytes: '; curl -sk -m 10 https://127.0.0.1:8098/b3d-login-bridge.js 2>/dev/null | wc -c
echo -n '  含本地表单: '; curl -sk -m 10 https://127.0.0.1:8098/b3d-login-bridge.js 2>/dev/null | grep -c 'b3d-login-form'
echo -n '  含密码端点: '; curl -sk -m 10 https://127.0.0.1:8098/b3d-login-bridge.js 2>/dev/null | grep -c 'password-login'