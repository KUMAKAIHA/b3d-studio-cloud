#!/bin/bash
# Acceptance: can this deployment GUI reach the cloud?
#
# The earlier version grepped the emitted JS for "/cloud". That proves the string is
# there, not that the endpoint upgrades and answers - and a hand-written client showed
# the difference is real (it got a ready event and a correlated reply). So check 5
# speaks the protocol instead of reading the source.
set -u
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"
S=root@192.168.100.211

ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no $S "bash -s" <<'REMOTE'
set -u
W=/opt/b3d/www
ok=0; bad=0
chk() {
  local got="${2//[!0-9]/}"; got="${got:-0}"
  if [ "$3" = "gt0" ]; then
    if [ "$got" -gt 0 ]; then echo "  PASS  $1 ($got)"; ok=$((ok+1));
    else echo "  FAIL  $1 (got $got, want >0)"; bad=$((bad+1)); fi
  fi
}

echo "=== 1. the wasm carries the cloud stub ==="
CLOUD=$(strings $W/bambustudio.wasm 2>/dev/null | grep -c b3d_cloud)
chk "b3d_cloud symbols" "$((CLOUD + 0))" gt0

echo "=== 2. the page bridge is in the emitted js ==="
B3DC=$(grep -c B3DCloud $W/bambustudio.js 2>/dev/null || true); B3DC="${B3DC:-0}"
chk "B3DCloud defined" "$B3DC" gt0

echo "=== 3. the bridge targets the cloud socket ==="
SOCK=$(grep -c "/cloud" $W/bambustudio.js 2>/dev/null || true); SOCK="${SOCK:-0}"
chk "socket path present" "$SOCK" gt0

echo "=== 4. login bridge served with notices ==="
LB=$(curl -sk https://127.0.0.1:8140/b3d-login-bridge.js | grep -c b3d-notice || true); LB="${LB:-0}"
chk "login bridge notices" "$LB" gt0

echo "=== 5. the socket actually upgrades and answers ==="
PROBE=$(python3 /tmp/ws_probe2.py 2>&1)
echo "$PROBE" | sed "s/^/    /"
if echo "$PROBE" | grep -q "upgraded: True" && echo "$PROBE" | grep -q "has 02.09.02.: True"; then
  echo "  PASS  /cloud upgrade + reply"
  ok=$((ok+1))
else
  echo "  FAIL  /cloud did not upgrade or did not answer"
  bad=$((bad+1))
fi

echo
if [ $bad -eq 0 ]; then
  echo "VERDICT: READY ($ok checks passed) - the GUI can drive the cloud path"
  exit 0
else
  echo "VERDICT: NOT-READY ($bad failed, $ok passed)"
  exit 3
fi
REMOTE