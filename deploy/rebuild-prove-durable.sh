#!/bin/sh
# Prove the durability claim by actually doing it: recreate the container from the committed image and
# check the fixes survive. Without this the claim is an inference about the entrypoint's cp line.
set -u
TAG=b3d-adm:full-1214-1505
TMP=b3d-adm-durab
OLD=b3d-adm
PREV=$(docker ps -a --format '{{.Names}}' | grep 'b3d-adm-prev' | head -1)
h() { curl -sk -o /dev/null -m 6 -w '%{http_code}' https://127.0.0.1:8098/healthz 2>/dev/null || echo 000; }

echo '=== 基线 ==='
echo "  healthz: $(h)"
PASS=$(docker inspect $OLD --format '{{range .Config.Env}}{{println .}}{{end}}' | grep '^B3D_ADMIN_PASS=' | cut -d= -f2-)
[ -n "$PASS" ] || { echo '  cannot read admin pass'; exit 1; }

echo '=== 停旧容器，用新镜像重建（继承 TLS 卷）==='
docker stop $OLD >/dev/null 2>&1 && echo '  stopped'
docker rm -f "$TMP" >/dev/null 2>&1 || true
docker run -d --name "$TMP" --restart unless-stopped -p 8098:8100 --volumes-from "$PREV" \
  -e B3D_HOST=192.168.100.202 -e B3D_ADMIN_USER=admin -e "B3D_ADMIN_PASS=$PASS" \
  -e SSL_CERT_FILE=/etc/ssl/certs/ca-certificates.crt -e CURL_CA_BUNDLE=/etc/ssl/certs/ca-certificates.crt \
  -e B3D_AGENT_SEED=/var/lib/b3d/preseed \
  -v /opt/b3d/adm/b3d-agentd-new:/usr/local/bin/b3d-agentd \
  -v /root/b3d-entrypoint:/usr/local/bin/b3d-entrypoint \
  -v /opt/b3d/adm/agents:/var/lib/b3d \
  -v /opt/b3d/adm/data:/var/lib/b3d-admin \
  -v /opt/b3d/adm/www:/opt/b3d/www \
  "$TAG" >/dev/null && echo '  started'

echo '=== 等健康 ==='
ok=no
for i in $(seq 1 12); do sleep 4; c=$(h); echo "  t+$((i*4))s healthz=$c"; [ "$c" = 200 ] && { ok=yes; break; }; done

echo '=== 重建后修复是否仍在（关键）==='
echo -n '  www whoami: '; docker exec $TMP sh -c 'grep -c "cloud-login/whoami" /opt/b3d/www/b3d-login-bridge.js'
echo -n '  www 表单:   '; docker exec $TMP sh -c 'grep -c b3d-login-form /opt/b3d/www/b3d-login-bridge.js'
echo -n '  login whoami: '; docker exec $TMP sh -c 'grep -c whoami /opt/b3d/login.mjs'
echo -n '  nginx http_host: '; docker exec $TMP sh -c 'grep -c http_host /etc/nginx/sites-available/b3d'
echo -n '  /whoami 可用: '; curl -sk -m 12 https://127.0.0.1:8098/cloud-login/whoami 2>/dev/null | head -c 80; echo

if [ "$ok" = yes ]; then
  echo '=== 成功：改名 ==='
  docker rm -f $OLD >/dev/null 2>&1
  docker rename $TMP $OLD && echo "  $TMP -> $OLD"
  echo -n '  镜像: '; docker inspect $OLD --format '{{.Config.Image}}'
else
  echo '=== 失败：回滚 ==='
  docker logs --tail 8 $TMP 2>&1 | sed 's/^/    /'
  docker rm -f $TMP >/dev/null 2>&1
  docker start $PREV >/dev/null 2>&1 && echo '  previous restarted'
  for i in $(seq 1 8); do c=$(h); echo "  rollback $i: $c"; [ "$c" = 200 ] && break; sleep 3; done
  exit 1
fi