#!/bin/bash
# The device page references ../homepage/js/*.js, but the official tree ships only
# homepage3/ and it lacks three of those files. Find where they actually live.
set -u
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"

ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no root@192.168.100.211 "bash -s" <<'REMOTE'
set -u
R=/opt/b3d/www/resources
for f in jquery-3.6.0.min.js json2.js globalapi.js home.js; do
  hit=$(find "$R" -name "$f" 2>/dev/null | head -3)
  if [ -n "$hit" ]; then
    echo "  $f ->"
    echo "$hit" | sed 's/^/      /'
  else
    echo "  $f -> NOT FOUND anywhere under resources/"
  fi
done
REMOTE
