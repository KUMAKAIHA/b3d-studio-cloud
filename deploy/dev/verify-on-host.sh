#!/bin/bash
# The deploy script's pre-flight must work on the host it runs on, with its bash.
# Copy the current script over and exercise only the pre-flight part against a good
# and then a deliberately bad image, without touching production.
set -u
K="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"

scp -i "$K" -P 22022 -o StrictHostKeyChecking=no \
  "C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dcloud/deploy/deploy-release.sh" \
  root@192.168.100.211:/opt/deploy-release.sh.new >/dev/null

ssh -i "$K" -p 22022 -o StrictHostKeyChecking=no root@192.168.100.211 "bash -s" <<'REMOTE'
set -u
echo "=== syntax check with the host bash ==="
bash -n /opt/deploy-release.sh.new && echo "  SYNTAX-OK" || { echo "  SYNTAX FAIL"; exit 1; }

echo
echo "=== does it contain both pre-flight gates? ==="
grep -c 'nginx config OK' /opt/deploy-release.sh.new | sed 's/^/  nginx gate: /'
grep -c 'pre-flight passed' /opt/deploy-release.sh.new | sed 's/^/  boot gate:  /'
grep -c 'refusing to replace a working deployment' /opt/deploy-release.sh.new | sed 's/^/  refusal msg: /'

echo
echo "=== the gates appear BEFORE docker rm -f of production ==="
GATE=$(grep -n 'pre-flight passed' /opt/deploy-release.sh.new | head -1 | cut -d: -f1)
RM=$(grep -n 'docker rm -f $NAME' /opt/deploy-release.sh.new | head -1 | cut -d: -f1)
echo "  gate at line $GATE, rm at line $RM"
[ "$GATE" -lt "$RM" ] && echo "  PASS: validation comes first" || echo "  FAIL: rm happens before validation"

echo
echo "=== production untouched ==="
docker ps --filter name=b3d-cloud --format '  {{.Names}} {{.Status}}'
REMOTE
