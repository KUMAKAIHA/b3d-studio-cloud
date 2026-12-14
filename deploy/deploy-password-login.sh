#!/bin/sh
# Deploy the password-login endpoint into the login gateway, the way this container actually restarts.
#
# The previous attempt killed a process by pattern, matched the gateway, and the entrypoint - which runs
# `wait -n` on all five daemons - shut the whole container down. A file rollback then could not help.
#
# So: change the file, restart the CONTAINER (the entrypoint starts every daemon itself), and verify the
# service - not the artifact. Rollback is a container restart after restoring the file.
set -u
C=b3d-adm
NEW=/tmp/login-pw.mjs
DST=/opt/b3d/login.mjs

h() { curl -sk -o /dev/null -m 6 -w '%{http_code}' https://127.0.0.1:8098/healthz 2>/dev/null || echo 000; }
ports() { docker exec $C sh -c 'ss -tln 2>/dev/null | awk "NR>1{print \$4}"' 2>/dev/null | sort -u | tr '\n' ' '; }

echo '=== 0. 基线 ==='
echo "  healthz before: $(h)"
echo "  ports before:   $(ports)"
OLD=$(docker exec $C sh -c "md5sum $DST | cut -d' ' -f1")
echo "  login.mjs md5:  $OLD"

echo '=== 1. 备份 + 部署文件 ==='
docker exec $C sh -c "cp -a $DST $DST.bak-pw2-\$(date +%H%M) && echo '  backup made'"
docker cp "$NEW" $C:$DST || { echo '  cp FAILED'; exit 1; }
echo -n '  new md5: '; docker exec $C sh -c "md5sum $DST | cut -d' ' -f1"

echo '=== 2. 重启容器（entrypoint 自己拉起全部守护）==='
docker restart $C >/dev/null 2>&1 && echo '  restarted'

echo '=== 3. 等服务（最多 60s）==='
ok=no
for i in $(seq 1 15); do
  sleep 4
  c=$(h)
  echo "  t+$((i*4))s healthz=$c"
  [ "$c" = 200 ] && { ok=yes; break; }
done
echo "  ports after: $(ports)"

echo '=== 4. 验证端点 ==='
ep=$(curl -sk -o /dev/null -m 10 -w '%{http_code}' -X POST -H 'content-type: application/json' -d '{}' https://127.0.0.1:8098/cloud-login/password-login 2>/dev/null)
echo "  POST /password-login -> $ep  (400 = 已部署且要求凭据)"
echo -n '  base_url: '; curl -sk -m 8 https://127.0.0.1:8098/cloud-login/get_localhost_url 2>/dev/null; echo
echo -n '  status:   '; curl -sk -m 8 https://127.0.0.1:8098/cloud-login/status 2>/dev/null; echo

if [ "$ok" != yes ]; then
  echo '=== 5. 失败：还原文件并重启 ==='
  BAK=$(docker exec $C sh -c "ls -1t $DST.bak-pw2-* 2>/dev/null | head -1")
  docker exec $C sh -c "cp $BAK $DST" && echo "  restored $BAK"
  docker restart $C >/dev/null 2>&1
  for i in $(seq 1 10); do sleep 4; c=$(h); echo "  rollback healthz $i: $c"; [ "$c" = 200 ] && break; done
  exit 1
fi
echo '=== OK ==='