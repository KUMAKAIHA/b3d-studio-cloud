#!/bin/sh
# Decisive experiment: restart agentd WHILE interception is up, so every plugin connection is new and
# therefore goes through the recorder. With REWRITE=1 the device-list path is renamed to the one the
# backend serves, keeping the plugin's own Authorization header.
#
# Why the restart is necessary: the plugin holds keep-alive connections opened before /etc/hosts was
# changed. Requests on those go straight to the real IP and never reach the recorder - which is why
# bind_list was missing from every capture while its 404 body matched the API byte for byte.
#
# Test host only. agentd runs under a supervisor that restarts it in ~1s; login state lives in the
# agent config dirs on disk, so it should survive.
set -u
C=b3d-adm
B=/tmp/tls

restore() {
  echo '--- restore ---'
  docker exec $C sh -c 'for p in $(ls /proc | grep -E "^[0-9]+$"); do [ -r /proc/$p/cmdline ] && c=$(tr "\0" " " < /proc/$p/cmdline) && case "$c" in *proxy.cjs*) kill -9 $p 2>/dev/null;; esac; done; echo "  proxy killed"'
  docker exec $C sh -c "[ -f $B/hosts.bak ] && cp $B/hosts.bak /etc/hosts && echo '  hosts restored'" 2>/dev/null
  docker exec $C sh -c "[ -f $B/ca.bak ] && cp $B/ca.bak /etc/ssl/certs/ca-certificates.crt && echo '  ca restored'" 2>/dev/null
  docker exec $C sh -c "rm -rf $B" 2>/dev/null
  echo '--- verify ---'
  docker exec $C sh -c 'echo -n "  redirects="; grep -c bambulab /etc/hosts 2>/dev/null || echo 0'
  docker exec $C sh -c 'echo -n "  listeners443="; ss -tln 2>/dev/null | grep -c ":443 " || echo 0'
  docker exec $C sh -c 'echo -n "  api="; curl -s -o /dev/null -m 15 -w "%{http_code}\n" https://api.bambulab.cn/v1/iot-service/api/slicer/resource'
  echo -n '  healthz='; curl -sk -o /dev/null -m 10 -w '%{http_code}\n' https://127.0.0.1:8098/healthz
}
trap restore EXIT INT TERM

echo '--- setup ---'
docker exec $C sh -c "mkdir -p $B && cd $B && openssl req -x509 -newkey rsa:2048 -nodes -keyout key.pem -out cert.pem -days 1 -subj '/CN=api.bambulab.cn' -addext 'subjectAltName=DNS:api.bambulab.cn,DNS:bambulab.cn,DNS:api.bambulab.com,DNS:www.bambulab.com' >/dev/null 2>&1"
docker exec $C sh -c "cp /etc/hosts $B/hosts.bak && cp /etc/ssl/certs/ca-certificates.crt $B/ca.bak"
docker cp /tmp/tls-recorder.cjs $C:/tmp/tls/proxy.cjs >/dev/null
docker exec $C sh -c "cat $B/cert.pem >> /etc/ssl/certs/ca-certificates.crt; printf '127.0.0.1 api.bambulab.cn\n127.0.0.1 bambulab.cn\n127.0.0.1 api.bambulab.com\n127.0.0.1 www.bambulab.com\n' >> /etc/hosts"
echo -n '  hosts now: '; docker exec $C sh -c 'grep -c bambulab /etc/hosts'
docker exec $C sh -c "cd $B && nohup env REWRITE=1 node proxy.cjs > out.log 2>&1 & echo '  recorder up'"
sleep 3
echo -n '  listener: '; docker exec $C sh -c 'ss -tln 2>/dev/null | grep -c ":443 "'
echo -n '  proxy log: '; docker exec $C sh -c "cat $B/out.log 2>/dev/null | head -3 | tr '\n' ' '; echo"
echo
echo '--- restart agentd so all connections are fresh ---'
docker exec $C sh -c 'for p in $(ls /proc | grep -E "^[0-9]+$"); do [ -r /proc/$p/cmdline ] && c=$(tr "\0" " " < /proc/$p/cmdline) && case "$c" in *b3d-agentd*) kill -TERM $p 2>/dev/null && echo "  TERM agentd $p";; esac; done'
sleep 6
echo -n '  agentd pid: '; docker exec $C sh -c 'pgrep -f usr/local/bin/b3d-agentd | head -1'
echo
echo '--- trigger the GUI now ---'
cd /opt/b3d/pw && B3D_TARGET=https://127.0.0.1:8098/ timeout 200 node diag-printers.mjs > /tmp/exp.log 2>&1
echo "  diag exit=$?"
echo
echo '--- what the plugin asked, and got ---'
docker exec $C sh -c 'for f in $B/capture*.log; do [ -f "$f" ] || continue; echo "  file: $(basename $f)"; grep -E "REQ|AUTH|RESP|REWRITE" "$f" | tail -40; done'
echo
echo '--- cloud answers ---'
grep -E 'is_login|query_bind|ping_bind|user_tasks' /tmp/exp.log | head -8