#!/bin/sh
set -u
NEWIMG=b3d-adm:loginfix-1214-0833
OLD=b3d-adm
TMP=b3d-adm-fixvol
PREV=$(docker ps -a --format '{{.Names}}' | grep 'b3d-adm-prev' | head -1)
HZ='https://127.0.0.1:8098/healthz'
h() { curl -sk -o /dev/null -m 6 -w '%{http_code}' "$HZ" 2>/dev/null || echo 000; }
[ -n "$PREV" ] || { echo '  no rollback container'; exit 1; }
echo "  回滚点: $PREV"
PASS=$(docker inspect $OLD --format '{{range .Config.Env}}{{println .}}{{end}}' | grep '^B3D_ADMIN_PASS=' | cut -d= -f2-)
echo -n '  before cert: '; docker exec $OLD sh -c 'openssl x509 -in /etc/nginx/b3d-tls/server.crt -noout -fingerprint -sha256' 2>/dev/null
echo '=== 停当前，用 --volumes-from 继承原卷重建 ==='
docker stop $OLD >/dev/null 2>&1 && echo '  已停'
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
  "$NEWIMG" >/dev/null && echo '  已启动'
ok=no
for i in $(seq 1 10); do c=$(h); echo "  attempt $i: $c"; [ "$c" = "200" ] && { ok=yes; break; }; sleep 4; done
if [ "$ok" = yes ]; then
  echo -n '  after cert: '; docker exec "$TMP" sh -c 'openssl x509 -in /etc/nginx/b3d-tls/server.crt -noout -fingerprint -sha256' 2>/dev/null
  docker rename $TMP $OLD && echo "  $TMP -> $OLD"
  echo -n '  镜像: '; docker inspect $OLD --format '{{.Config.Image}}'
  echo -n '  healthz: '; h; echo
else
  echo '  失败，回滚'; docker logs --tail 8 $TMP 2>&1 | sed 's/^/    /'
  docker rm -f $TMP >/dev/null 2>&1
  docker start $PREV >/dev/null 2>&1 && echo '  已启动旧容器'
  exit 1
fi