#!/bin/bash
# Who is actually hitting this deployment, and are they getting errors?
# Earlier the nginx log showed a real client (192.168.100.203) 404ing on pages
# that should have existed - worth knowing whether that is still happening.
set -u
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"
S=root@192.168.100.211

ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no $S "bash -s" <<'REMOTE'
set -u
echo "=== recent access log: clients and status codes ==="
docker exec b3d-cloud sh -c '
  LOG=$(ls /var/log/nginx/access.log 2>/dev/null)
  [ -z "$LOG" ] && { echo "  no access log"; exit 0; }
  echo "  total lines: $(wc -l < "$LOG")"
  echo "  distinct clients:"
  awk "{print \$1}" "$LOG" | sort | uniq -c | sort -rn | head -5 | sed "s/^/    /"
  echo "  status distribution:"
  awk "{print \$9}" "$LOG" | sort | uniq -c | sort -rn | head -6 | sed "s/^/    /"
  echo "  recent 4xx/5xx (last 6):"
  awk "\$9 ~ /^[45]/ {print \"    \" \$1 \" \" \$7 \" -> \" \$9}" "$LOG" | tail -6
'

echo
echo "=== error log: last 5 distinct problems ==="
docker exec b3d-cloud sh -c '
  E=/var/log/nginx/error.log
  [ -f "$E" ] || { echo "  no error log"; exit 0; }
  grep -oE "open\(\) \"[^\"]+\" failed[^,]*" "$E" 2>/dev/null | sort -u | tail -5 | sed "s/^/    /"
  echo "  ---"
  tail -3 "$E" | cut -c1-160 | sed "s/^/    /"
'
REMOTE
