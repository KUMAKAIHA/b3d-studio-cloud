#!/bin/sh
# Make the running container's state durable without depending on a GHCR pull.
#
# The repo already carries every fix and CI builds pass, so the image WILL have them eventually - but the
# running container's fixes (password form, whoami, chip) live only in its writable layer while the pull
# keeps stalling on the same layer as before. Committing the live container gives a durable local image
# now; the build remains the canonical source for the next environment.
#
# `docker commit --pause` stops the filesystem briefly so the image is consistent. It caused a momentary
# healthz 000 in an earlier round (harmless, self-clearing) - noted so it is not mistaken for a failure.
set -u
C=b3d-adm
TAG="b3d-adm:full-$(date +%m%d-%H%M)"

echo '=== 0. 提交前的容器状态 ==='
echo -n '  healthz: '; curl -sk -o /dev/null -m 6 -w '%{http_code}\n' https://127.0.0.1:8098/healthz
echo -n '  whoami:  '; curl -sk -m 12 https://127.0.0.1:8098/cloud-login/whoami 2>/dev/null | head -c 90; echo

echo '=== 1. commit ==='
docker commit --pause $C "$TAG" >/dev/null 2>&1 && echo "  committed -> $TAG" || { echo '  commit FAILED'; exit 1; }

echo '=== 2. 验证新镜像含全部修复 ==='
docker run --rm --entrypoint sh "$TAG" -c '
  echo -n "  login.mjs whoami:  "; grep -c whoami /opt/b3d/login.mjs;
  echo -n "  login.mjs pwlogin: "; grep -c password-login /opt/b3d/login.mjs;
  echo -n "  bridge whoami:     "; grep -c "cloud-login/whoami" /opt/b3d/www/b3d-login-bridge.js;
  echo -n "  bridge 表单:       "; grep -c b3d-login-form /opt/b3d/www/b3d-login-bridge.js;
  echo -n "  nginx http_host:   "; grep -c http_host /etc/nginx/sites-available/b3d'

echo '=== 3. 服务恢复 ==='
for i in 1 2 3 4 5; do
  c=$(curl -sk -o /dev/null -m 6 -w '%{http_code}' https://127.0.0.1:8098/healthz 2>/dev/null)
  echo "  healthz $i: $c"
  [ "$c" = "200" ] && break
  sleep 3
done