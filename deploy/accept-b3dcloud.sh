#!/bin/bash
# Acceptance: can this deployment GUI reach the cloud?
#
# Each check is independent because the failures look identical from outside:
# a click that does nothing could be any of three causes.
#
# The wasm check reads the WHOLE file. An earlier version read 2 MB over HTTP and
# would report "no symbols" for a correct 64 MB module, because the string can sit
# anywhere in it.
set -u
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"
S=root@192.168.100.211

ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no $S "bash -s" <<'REMOTE'
set -u
W=/opt/b3d/www

echo "asset sizes"
printf "  js   %s\n" "$(stat -c%s $W/bambustudio.js 2>/dev/null || echo missing)"
printf "  wasm %s\n" "$(stat -c%s $W/bambustudio.wasm 2>/dev/null || echo missing)"
echo

JS=$W/bambustudio.js
b3dcloud=$(grep -c B3DCloud "$JS" 2>/dev/null || true)
socket=$(grep -c /cloud "$JS" 2>/dev/null || true)
echo "CHECK 1  B3DCloud in bambustudio.js     : ${b3dcloud:-0}"
echo "CHECK 2  /cloud in bambustudio.js        : ${socket:-0}"

CLOUD=$(strings "$W/bambustudio.wasm" 2>/dev/null | grep -c b3d_cloud || true)
echo "CHECK 3  b3d_cloud strings in wasm       : ${CLOUD:-0}"

LB=$(curl -sk https://127.0.0.1:8140/b3d-login-bridge.js | grep -c b3d-notice || true)
echo "CHECK 4  login bridge served w/ notices  : ${LB:-0}"

echo
if [ "${b3dcloud:-0}" -gt 0 ] && [ "${socket:-0}" -gt 0 ] && [ "${CLOUD:-0}" -gt 0 ]; then
  echo "VERDICT: READY - the GUI can drive the cloud path"
  exit 0
else
  echo "VERDICT: NOT-READY - stock stub or bridge missing (expected until the patched bundle lands)"
  exit 3
fi
REMOTE