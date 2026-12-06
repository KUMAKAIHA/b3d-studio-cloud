#!/bin/bash
# Pull the built wasm bundle onto the serving host (run ON 211).
# The build host has no trust relationship with us, so we fetch over HTTP
# instead of rsync/ssh. Expect ~432 MB total; run it detached.
set -u
SRC="${SRC:-http://192.168.100.202:8901}"
DST="${DST:-/opt/b3d/www}"
mkdir -p "$DST"
cd "$DST"
for f in bambustudio.html bambustudio.js bambustudio.wasm bambustudio.data; do
  echo "--- $f ---"
  if [ -s "$f" ] && [ "$f" != "bambustudio.html" ]; then echo "already present, skip"; ls -l "$f"; continue; fi
  curl -sSL --retry 3 --retry-delay 2 -C - -o "$f" "$SRC/$f" || { echo "FAIL $f"; exit 1; }
  ls -l "$f"
done
[ -f bambustudio.html ] && mv -f bambustudio.html index.html
echo "=== total ==="
du -sh "$DST"
echo PULL-DONE
