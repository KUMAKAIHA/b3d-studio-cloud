#!/bin/sh
# Recreate b3d-adm from the patched image, preserving every mount/port/env, with rollback.
#
# Why: the login fix lives in the container's writable layer today. Any `docker run` from the
# underlying image, any `compose up`, any image swap silently reverts it and sign-in breaks again.
# The patched image (b3d-adm:loginfix-*) carries both fixes, so swapping the container onto it makes
# the fix durable.
#
# Order matters and got it wrong the first time: a new container cannot bind 8098 while the old one
# holds it, so the old one must stop BEFORE the new one starts. That is also why the rollback branch
# restarts the old container rather than assuming it kept running.
set -u
NEWIMG=${NEWIMG:-b3d-adm:loginfix-1214-0833}
OLD=b3d-adm
TMP=b3d-adm-new
HZ='https://127.0.0.1:8098/healthz'

h() { curl -sk -o /dev/null -m 6 -w '%{http_code}' "$HZ" 2>/dev/null || echo 000; }

echo '=== 0. 前置检查 ==='
docker image inspect "$NEWIMG" >/dev/null 2>&1 || { echo "  missing image $NEWIMG"; exit 1; }
echo "  新镜像: $NEWIMG"
echo "  当前 healthz: $(h)"
PASS=$(docker inspect $OLD --format '{{range .Config.Env}}{{println .}}{{end}}' | grep '^B3D_ADMIN_PASS=' | cut -d= -f2-)
[ -n "$PASS" ] || { echo '  cannot read B3D_ADMIN_PASS'; exit 1; }
echo '  admin 口令已读取'

echo '=== 1. 停旧容器（释放 8098）==='
docker stop $OLD >/dev/null 2>&1 && echo '  已停'
sleep 2

echo '=== 2. 用新镜像启动 ==='
docker rm -f "$TMP" >/dev/null 2>&1 || true
docker run -d --name "$TMP" \
  --restart unless-stopped \
  -p 8098:8100 \
  -e B3D_HOST=192.168.100.202 \
  -e B3D_ADMIN_USER=admin \
  -e "B3D_ADMIN_PASS=$PASS" \
  -e SSL_CERT_FILE=/etc/ssl/certs/ca-certificates.crt \
  -e CURL_CA_BUNDLE=/etc/ssl/certs/ca-certificates.crt \
  -e B3D_AGENT_SEED=/var/lib/b3d/preseed \
  -v /opt/b3d/adm/b3d-agentd-new:/usr/local/bin/b3d-agentd \
  -v /root/b3d-entrypoint:/usr/local/bin/b3d-entrypoint \
  -v /opt/b3d/adm/agents:/var/lib/b3d \
  -v /opt/b3d/adm/data:/var/lib/b3d-admin \
  -v /opt/b3d/adm/www:/opt/b3d/www \
  "$NEWIMG" >/dev/null || { echo '  docker run FAILED'; docker start $OLD >/dev/null 2>&1; exit 1; }
echo '  新容器已启动'

echo '=== 3. 等待健康 ==='
ok=no
for i in $(seq 1 12); do
  c=$(h)
  echo "  attempt $i: $c"
  [ "$c" = "200" ] && { ok=yes; break; }
  sleep 4
done

if [ "$ok" = yes ]; then
  echo '=== 4. 成功 ==='
  docker rename $OLD b3d-adm-prev-$(date +%m%d-%H%M) && echo '  旧容器保留为回滚点'
  docker rename $TMP $OLD && echo "  $TMP -> $OLD"
  echo -n '  运行镜像: '; docker inspect $OLD --format '{{.Config.Image}}'
  echo -n '  base_url: '; curl -sk -m 8 https://127.0.0.1:8098/cloud-login/get_localhost_url; echo
  echo -n '  healthz:  '; h; echo
else
  echo '=== 4. 失败，回滚 ==='
  docker logs --tail 8 $TMP 2>&1 | sed 's/^/    /'
  docker rm -f $TMP >/dev/null 2>&1
  docker start $OLD >/dev/null 2>&1 && echo '  旧容器已重启'
  for i in $(seq 1 10); do c=$(h); echo "  回滚 healthz $i: $c"; [ "$c" = "200" ] && break; sleep 3; done
  exit 1
fi