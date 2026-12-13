#!/bin/bash
# Full runbook rehearsal for the pending 211 upgrade, executed against the TEST host.
#
# Each of the four deploy scripts has been tested in isolation. This runs them in the order an operator
# would actually use them, on one host, with real-browser acceptance at every state that could ship.
# If this passes, the 211 procedure has been executed end to end rather than assembled from parts.
set -uo pipefail
cd /c/Users/Admin/Documents/deepseek-harness/default-workspace/b3dcloud || exit 1

KEY=/c/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell
HOST=192.168.100.202
export B3D_CONTAINER=b3d-adm B3D_WWW=/opt/b3d/adm/www B3D_PORT=8098 B3D_SSH_KEY=$KEY

SSH() { ssh -i "$KEY" -p 22022 -o BatchMode=yes -o StrictHostKeyChecking=no root@$HOST "$@"; }
state() { SSH "m=\$(md5sum /opt/b3d/adm/www/bambustudio.wasm 2>/dev/null | cut -d' ' -f1); h=\$(curl -sk -o /dev/null -w '%{http_code}' https://127.0.0.1:8098/healthz); c=\$(ls -d /opt/b3d/adm/www* 2>/dev/null | wc -l); d=\$(df -h /opt | tail -1 | awk '{print \$4}'); echo \"    md5=\$m healthz=\$h copies=\$c disk=\$d\""; }
accept() { SSH 'cd /opt/b3d/pw && B3D_TARGET=https://127.0.0.1:8098/ node accept-web.mjs 2>&1' | tail -13; }

echo '============== STEP 0: baseline + provenance gate =============='
state
bash deploy/check-target-provenance.sh $HOST 2>&1 | tail -6

echo
echo '============== STEP 1: deploy a different bundle =============='
bash deploy/deploy-bundle.sh wasm-20261212-083306-f71a235 $HOST 2>&1 | tail -5
state
echo '--- acceptance after step 1 ---'
accept

echo
echo '============== STEP 2: prune =============='
bash deploy/prune-bundles.sh $HOST 2>&1 | tail -7
state

echo
echo '============== STEP 3: roll back to the previous generation =============='
bash deploy/rollback-bundle.sh $HOST 2>&1 | tail -7
state
echo '--- acceptance after rollback ---'
accept

echo
echo '============== STEP 4: prune again, final state =============='
bash deploy/prune-bundles.sh $HOST 2>&1 | tail -6
state

echo
echo '=== RUNBOOK COMPLETE ==='