#!/bin/bash
# The device page references ../homepage/js/{jquery,json2,globalapi,home}.js, but the
# official tree ships only homepage3/ and it holds just home.js. Those four files DO
# exist in login/js and guide/js. Create the directory the page expects and copy them
# in, so the Device tab's setup page can run.
#
# This does not modify any upstream file - it adds the path the html asks for.
set -u
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"

ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no root@192.168.100.211 "bash -s" <<'REMOTE'
set -u
W=/opt/b3d/www/resources/web
SRC=$W/login/js
DST=$W/homepage/js

mkdir -p "$DST"
for f in jquery-3.6.0.min.js json2.js globalapi.js; do
  if [ -f "$SRC/$f" ] && [ ! -f "$DST/$f" ]; then
    cp -f "$SRC/$f" "$DST/$f" && echo "  copied $f"
  fi
done
if [ -f "$W/homepage3/js/home.js" ] && [ ! -f "$DST/home.js" ]; then
  cp -f "$W/homepage3/js/home.js" "$DST/home.js" && echo "  copied home.js from homepage3"
fi

echo
echo "=== re-check the device page ==="
for ref in jquery-3.6.0.min.js json2.js globalapi.js home.js; do
  if [ -f "$DST/$ref" ]; then echo "  OK   homepage/js/$ref"; else echo "  MISS homepage/js/$ref"; fi
done

echo
echo "=== over HTTP ==="
for f in jquery-3.6.0.min.js json2.js globalapi.js home.js; do
  printf "  /bambu/resources/web/homepage/js/%s  " "$f"
  curl -sk -o /dev/null -w "%{http_code}\n" "https://127.0.0.1:8140/bambu/resources/web/homepage/js/$f"
done
REMOTE
