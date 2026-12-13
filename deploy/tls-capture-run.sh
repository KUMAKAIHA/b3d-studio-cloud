#!/bin/sh
# One diagnostic pass: set up interception, RUN THE BROWSER INSIDE THE WINDOW, read the capture, restore.
#
# The previous version started the recorder and exited immediately - the trap fired before the browser was
# ever triggered, so the capture was empty. The trigger has to be inside the window, not after it.
set -u
C=b3d-adm
B=/tmp/tls

restore() {
  echo '--- restore ---'
  # pkill -f matched nothing last time because the process cmdline is 'node proxy.cjs', not the full path.
  # Match on the script name and scan /proc so it cannot silently miss.
  docker exec $C sh -c 'for p in $(ls /proc | grep -E "^[0-9]+$"); do [ -r /proc/$p/cmdline ] && c=$(tr "\0" " " < /proc/$p/cmdline) && case "$c" in *proxy.cjs*) kill -9 $p 2>/dev/null;; esac; done; echo "  proxy killed"'
  docker exec $C sh -c "[ -f $B/hosts.bak ] && cp $B/hosts.bak /etc/hosts && echo '  hosts restored in place'" 2>/dev/null
  docker exec $C sh -c "[ -f $B/ca.bak ] && cp $B/ca.bak /etc/ssl/certs/ca-certificates.crt && echo '  ca restored in place'" 2>/dev/null
  docker exec $C sh -c "rm -rf $B" 2>/dev/null
  echo '--- verify ---'
  docker exec $C sh -c 'echo -n "  redirects="; grep -c "127.0.0.1 api.bambulab" /etc/hosts 2>/dev/null || echo 0'
  docker exec $C sh -c 'echo -n "  listeners443="; ss -tln 2>/dev/null | grep -c ":443 " || echo 0'
  docker exec $C sh -c 'echo -n "  ca_selfsigned="; grep -c "CN=api.bambulab.cn" /etc/ssl/certs/ca-certificates.crt 2>/dev/null || echo 0'
  docker exec $C sh -c 'echo -n "  api="; curl -s -o /dev/null -m 15 -w "%{http_code}\n" https://api.bambulab.cn/v1/iot-service/api/slicer/resource'
  echo -n '  healthz='; curl -sk -o /dev/null -m 10 -w '%{http_code}\n' https://127.0.0.1:8098/healthz
}
trap restore EXIT INT TERM

echo '--- setup ---'
docker exec $C sh -c "mkdir -p $B && cd $B && openssl req -x509 -newkey rsa:2048 -nodes -keyout key.pem -out cert.pem -days 1 -subj '/CN=api.bambulab.cn' -addext 'subjectAltName=DNS:api.bambulab.cn,DNS:bambulab.cn,DNS:api.bambulab.com,DNS:www.bambulab.com,DNS:us.mqtt.bambulab.com,DNS:cn.mqtt.bambulab.com' >/dev/null 2>&1 && echo '  cert ok'"
docker exec $C sh -c "cp /etc/hosts $B/hosts.bak && cp /etc/ssl/certs/ca-certificates.crt $B/ca.bak && echo '  backups ok'"
docker cp /tmp/tls-recorder.cjs $C:/tmp/tls/proxy.cjs >/dev/null && echo '  recorder in place'
docker exec $C sh -c "cat $B/cert.pem >> /etc/ssl/certs/ca-certificates.crt; \
  for h in api.bambulab.cn bambulab.cn api.bambulab.com www.bambulab.com \
           us.mqtt.bambulab.com cn.mqtt.bambulab.com api.bambulab.cn.app; do \
    printf '127.0.0.1 %s\n' \"\$h\" >> /etc/hosts; done; echo '  interception on (multiple hosts)'"
docker exec $C sh -c "cd $B && nohup env REWRITE=${REWRITE:-0} node proxy.cjs > out.log 2>&1 & echo \"  recorder up (REWRITE=${REWRITE:-0})\""
sleep 2

echo '--- trigger the browser INSIDE the window ---'
cd /opt/b3d/pw && B3D_TARGET=https://127.0.0.1:8098/ timeout 180 node diag-printers.mjs > /tmp/authrun.log 2>&1
echo "  diag exit=$?"
sleep 2

echo '--- cloud answers while rewritten ---'
grep -E 'query_bind|ping_bind|bind ' /tmp/authrun.log 2>/dev/null | head -6
echo '--- capture ---'
docker exec $C sh -c 'for f in $B/capture*.log; do [ -f "$f" ] || continue; echo "  --- $(basename $f) ---"; cat "$f" | head -60; done'