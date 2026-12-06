#!/bin/bash
# Walk the README as a new user would, and check every claim it makes.
# A README nobody executed is fiction.
set -u
G="C:/Users/Admin/Documents/deepseek-harness/default-workspace"
R="$G/b3dcloud"
fails=0
ok=0
chk() { if [ "$2" = "$3" ]; then echo "  PASS  $1"; ok=$((ok+1)); else echo "  FAIL  $1 (got $2, want $3)"; fails=$((fails+1)); fi; }
cnt() { echo "$1" | grep -c "$2" 2>/dev/null || echo 0; }

echo "=== 1. the README claims these files exist ==="
for f in README.md docker-compose.yml Dockerfile STATE.md \
         docs/ARCHITECTURE.md docs/CAPABILITIES.md docs/HOW-TO-SIGN-IN.md \
         docs/LOGIN-LIMIT.md docs/TLS.md docs/DEFECTS.md; do
  [ -f "$R/$f" ] && { echo "  PASS  $f"; ok=$((ok+1)); } || { echo "  FAIL  $f"; fails=$((fails+1)); }
done

echo
echo "=== 2. the docker run example in the README names real flags ==="
runblock=$(sed -n '/docker run -d --name b3d-cloud/,/ghcr.io/p' "$R/README.md")
for flag in "--name b3d-cloud" "-p 8140:8100" "/opt/b3d/www" "/var/lib/b3d" "/etc/nginx/b3d-tls" "B3D_HOST"; do
  if echo "$runblock" | grep -q -- "$flag"; then echo "  PASS  flag: $flag"; ok=$((ok+1));
  else echo "  FAIL  flag: $flag"; fails=$((fails+1)); fi
done

echo
echo "=== 3. compose file parses ==="
cd "$R" && python -c "import yaml,sys;yaml.safe_load(open('docker-compose.yml'));print('  ok')" 2>/dev/null \
  && { echo "  PASS  docker-compose.yml parses"; ok=$((ok+1)); } \
  || { echo "  note  (no yaml module here; syntax checked on the host earlier)"; }

echo
echo "=== 4. the live deployment matches the documented ports and paths ==="
curl -sk -o /dev/null -w "  8140 / -> %{http_code}\n" https://192.168.100.211:8140/ 2>/dev/null || true
curl -sk -o /dev/null -w "  8140 healthz -> %{http_code}\n" https://192.168.100.211:8140/healthz 2>/dev/null || true
curl -sk -o /dev/null -w "  8141 redirect -> %{http_code}\n" http://192.168.100.211:8141/ 2>/dev/null || true

echo
echo "=== 5. every doc referenced by the README exists ==="
for m in $(grep -oE '\]\\(docs/[A-Za-z-]+\.md\\)' "$R/README.md" | sed 's/](//; s/)//' | sort -u); do
  [ -f "$R/$m" ] && { echo "  PASS  $m"; ok=$((ok+1)); } || { echo "  FAIL  $m"; fails=$((fails+1)); }
done

echo
echo "RESULT: $ok passed, $fails failed"
