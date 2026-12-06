#!/bin/bash
# Deploy the image with /reset and prove the state machine behaves.
set -u
T=$(cat /tmp/ghtoken)
echo "$T" | docker login ghcr.io -u KUMAKAIHA --password-stdin >/dev/null 2>&1
docker pull ghcr.io/kumakaiha/b3d-studio-cloud:latest 2>&1 | tail -1
PORT=8140 bash /opt/deploy-release.sh 2>&1 | tail -6

echo
echo "=== 1. put it in a failed state with a bad ticket ==="
curl -sk -o /dev/null "https://127.0.0.1:8140/cloud-login/callback?ticket=bad-one"
sleep 1
curl -sk https://127.0.0.1:8140/cloud-login/status; echo

echo "=== 2. reset must clear it ==="
curl -sk https://127.0.0.1:8140/cloud-login/reset; echo
curl -sk https://127.0.0.1:8140/cloud-login/status; echo

echo "=== 3. a second bad attempt still reports the plugin's verdict ==="
curl -sk -o /dev/null "https://127.0.0.1:8140/cloud-login/callback?ticket=bad-two"
sleep 1
curl -sk https://127.0.0.1:8140/cloud-login/status; echo

echo "=== 4. reset again, must be idle before a real attempt ==="
curl -sk https://127.0.0.1:8140/cloud-login/reset >/dev/null
curl -sk https://127.0.0.1:8140/cloud-login/status; echo

echo
echo "=== probes ==="
for p in / /bambustudio.wasm /cloud-login/status /healthz; do
  echo -n "  $p "; curl -sk -o /dev/null -w '%{http_code}\n' "https://127.0.0.1:8140$p"
done
