#!/bin/bash
# Map each shipped web page to its entry html, so a request can be pointed at the
# real file rather than a guessed name.
set -u
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"
S=root@192.168.100.211

ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no $S '
cd /opt/b3d/www/resources/web 2>/dev/null || { echo "no resources/web"; exit 1; }
echo "=== page -> entry html ==="
for d in */; do
  n=${d%/}
  f=$(ls "$d"*.html 2>/dev/null | head -1)
  if [ -n "$f" ]; then
    code=$(curl -sk -o /dev/null -w "%{http_code}" "https://127.0.0.1:8140/bambu/resources/web/$f")
    echo "  $n -> $(basename "$f")  [$code]"
  else
    echo "  $n -> (no html)"
  fi
done
'
