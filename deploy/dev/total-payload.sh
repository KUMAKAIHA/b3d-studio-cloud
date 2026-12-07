#!/bin/bash
# Total first-load payload with gzip now enabled on production.
set -u
B=https://192.168.100.211:8140
total=0
for p in bambustudio.wasm bambustudio.js bambustudio.data; do
  n=$(curl -sk -o /dev/null -H "Accept-Encoding: gzip" -w "%{size_download}" "$B/$p")
  printf "  %-22s %6.1f MB\n" "$p" "$(echo "scale=1; $n/1048576" | bc)"
  total=$((total + n))
done
printf "  %-22s %6.1f MB (was 431.9 MB)\n" "TOTAL" "$(echo "scale=1; $total/1048576" | bc)"
echo
echo "=== and the app still loads? ==="
curl -sk -o /dev/null -w "  index=%{http_code}\n" "$B/"