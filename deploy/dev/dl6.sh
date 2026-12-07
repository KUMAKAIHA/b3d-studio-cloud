#!/bin/bash
# Six simultaneous full downloads, no browser involved. If these complete, the earlier
# failure was client-side contention; if they truncate, the server is the constraint.
set -u
B=https://192.168.100.211:8140
OUTDIR=/tmp/dl6
rm -rf "$OUTDIR"; mkdir -p "$OUTDIR"

echo "=== six parallel downloads of bambustudio.data (142 MB each) ==="
for i in 1 2 3 4 5 6; do
  ( curl -sk -m 300 -o "$OUTDIR/d$i" -w "  job $i: %{http_code} %{size_download} bytes %{time_total}s\n" \
      "$B/bambustudio.data" ) &
done
wait

echo
echo "=== sizes received ==="
for i in 1 2 3 4 5 6; do printf "  d%s: %s bytes\n" "$i" "$(stat -c%s "$OUTDIR/d$i" 2>/dev/null || echo 0)"; done
rm -rf "$OUTDIR"