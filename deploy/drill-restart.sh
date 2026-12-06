#!/bin/bash
# Restart drill: after a container restart, does everything still work unaided?
#
# This is the check that catches "it worked until the container restarted" - the
# resources alias, the TLS cert, the login bridge refresh and the agentd socket
# must all come back without a human.
set -u
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"
S=root@192.168.100.211

ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no $S "bash -s" <<'REMOTE'
set -u
echo "=== before ==="
docker exec b3d-cloud sh -c 'pgrep -c b3d-agentd' 2>/dev/null | sed 's/^/  agentd: /'
ls -d /opt/b3d/www/resources >/dev/null 2>&1 && echo "  resources: present" || echo "  resources: MISSING"
[ -L /opt/b3d/www/bambu/resources ] && echo "  alias: present" || echo "  alias: missing"

echo
echo "=== restart ==="
docker restart b3d-cloud >/dev/null
for i in $(seq 1 60); do
  c=$(curl -sk -o /dev/null -w '%{http_code}' https://127.0.0.1:8140/healthz 2>/dev/null || echo 000)
  [ "$c" = "200" ] && { echo "  healthy after ${i}s"; break; }
  sleep 1
done

echo
echo "=== after (nothing touched by hand) ==="
docker exec b3d-cloud sh -c 'pgrep -c b3d-agentd' 2>/dev/null | sed 's/^/  agentd: /'
[ -L /opt/b3d/www/bambu/resources ] && echo "  alias: present" || echo "  alias: RECREATED-AT-BOOT?" 
echo -n "  alias target ok: "; curl -sk -o /dev/null -w '%{http_code}\n' https://127.0.0.1:8140/bambu/resources/web/homepage3/home.html

echo
echo "=== the full probe set ==="
for p in / /bambustudio.wasm /cloud-login/status /healthz; do
  printf "  %-22s " "$p"; curl -sk -o /dev/null -w '%{http_code}\n' "https://127.0.0.1:8140$p"
done
printf "  %-22s " "/nothing-xyz (want 404)"; curl -sk -o /dev/null -w '%{http_code}\n' https://127.0.0.1:8140/nothing-xyz

echo
echo "=== entrypoint log ==="
docker logs b3d-cloud 2>&1 | tail -12
REMOTE
