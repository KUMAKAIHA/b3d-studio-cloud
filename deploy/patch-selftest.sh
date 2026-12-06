#!/bin/bash
# Exercise every branch of cmake-sync-patch.py before letting CI spend 50 minutes
# on it. Five silent defects came from trusting a step's own success message, so
# the patch gets a test matrix, not a happy path.
set -u
CM_REAL="${1:?path to a real CMakeLists.txt}"
PY=/opt/cmake-sync-patch.py
W=/tmp/pst; rm -rf $W; mkdir -p $W
fails=0
chk() { if [ "$2" = "$3" ]; then echo "  PASS  $1 ($2)"; else echo "  FAIL  $1 (got $2, want $3)"; fails=$((fails+1)); fi; }

echo "=== A. clean file: should patch and write back ==="
cp "$CM_REAL" $W/a.txt
before=$(grep -c 'b3d-cloud.js' $W/a.txt || true)
python3 $PY $W/a.txt >/dev/null 2>&1; rc=$?
after=$(grep -c 'b3d-cloud.js' $W/a.txt || true)
chk "rc" "$rc" "0"
chk "before" "$before" "0"
chk "after" "$after" "2"

echo "=== B. idempotent: run twice ==="
python3 $PY $W/a.txt >/dev/null 2>&1; rc2=$?
after2=$(grep -c 'b3d-cloud.js' $W/a.txt || true)
chk "rc" "$rc2" "0"
chk "no duplication" "$after2" "2"

echo "=== C. dry-run must not touch the file ==="
cp "$CM_REAL" $W/c.txt
python3 $PY $W/c.txt --dry-run >/dev/null 2>&1; rc3=$?
after3=$(grep -c 'b3d-cloud.js' $W/c.txt || true)
chk "rc" "$rc3" "0"
chk "unchanged" "$after3" "0"

echo "=== D. malformed input: must fail loudly, not ALL-PASS ==="
echo "nothing useful here" > $W/d.txt
python3 $PY $W/d.txt >/dev/null 2>&1; rc4=$?
chk "rc" "$rc4" "1"
untouched=$(grep -c 'b3d-cloud.js' $W/d.txt || true)
chk "untouched" "$untouched" "0"

echo "=== E. the exact CI follow-up must succeed on a patched file ==="
grep -q 'b3d-cloud.js' $W/a.txt; chk "grep -q" "$?" "0"

echo
echo "RESULT: $([ $fails -eq 0 ] && echo ALL-PASS || echo "$fails FAILURES")"
exit $([ $fails -eq 0 ] && echo 0 || echo 1)
