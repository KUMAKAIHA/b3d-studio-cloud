#!/bin/sh
# Deploy the read-only /probe endpoint so printer acceptance can be asserted numerically.
set -u
C=b3d-adm
h() { curl -sk -o /dev/null -m 6 -w '%{http_code}' https://127.0.0.1:8098/healthz 2>/dev/null || echo 000; }
echo "  基线 healthz: $(h)"
docker exec $C sh -c 'cp -a /opt/b3d/login.mjs /opt/b3d/login.mjs.bak-probe; echo "  backup ok"'
docker cp /tmp/login-probe.mjs $C:/opt/b3d/login.mjs || exit 1
docker exec $C sh -c 'chmod 644 /opt/b3d/login.mjs; md5sum /opt/b3d/login.mjs'
echo '=== 重启容器 ==='
docker restart $C >/dev/null 2>&1
ok=no
for i in $(seq 1 15); do sleep 4; c=$(h); echo "  t+$((i*4))s $c"; [ "$c" = 200 ] && { ok=yes; break; }; done
echo
echo '=== 验证 probe ==='
echo -n '  server_connected: '; curl -sk -m 15 'https://127.0.0.1:8098/cloud-login/probe?cmd=server_connected' 2>/dev/null; echo
echo -n '  is_login:         '; curl -sk -m 15 'https://127.0.0.1:8098/cloud-login/probe?cmd=is_login' 2>/dev/null; echo
echo -n '  bind:             '; curl -sk -m 20 'https://127.0.0.1:8098/cloud-login/probe?cmd=bind' 2>/dev/null; echo
echo -n '  白名单拦截:        '; curl -sk -m 10 'https://127.0.0.1:8098/cloud-login/probe?cmd=change_user' 2>/dev/null; echo
if [ "$ok" != yes ]; then echo '=== 失败回滚 ==='; docker exec $C sh -c 'cp /opt/b3d/login.mjs.bak-probe /opt/b3d/login.mjs'; docker restart $C >/dev/null 2>&1; exit 1; fi
echo '=== OK ==='