#!/bin/bash
# Is the callback reachable from outside the container, over TLS?
set -u
echo "=== from this machine to the public endpoint ==="
for p in /cloud-login/status /cloud-login/reset; do
  printf "  %-26s " "$p"
  curl -sk -m 12 -o /tmp/out.txt -w "%{http_code} " "https://192.168.100.211:8140$p" 2>/dev/null || echo -n "conn-fail "
  head -c 90 /tmp/out.txt 2>/dev/null
  echo
done
echo
echo "=== the callback path with a bad ticket, from outside ==="
curl -sk -m 60 -o /tmp/cb.txt -w "  status=%{http_code} time=%{time_total}s\n" \
  "https://192.168.100.211:8140/cloud-login/callback?ticket=outside-probe-0000" 2>/dev/null
echo "  body: $(head -c 120 /tmp/cb.txt 2>/dev/null)"
echo
echo "=== and the status after ==="
curl -sk -m 12 "https://192.168.100.211:8140/cloud-login/status" 2>/dev/null | head -c 150
echo