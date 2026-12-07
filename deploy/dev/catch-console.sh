#!/bin/bash
# The page stays on "Downloading data..." forever with 0 canvases. Capture the
# browser console and page errors through CDP so the real message is visible.
set -u
B=https://192.168.100.202:8098
C=/tmp/p.txt; rm -f $C
curl -sk -m 20 -c $C -o /dev/null -d "user=admin&pass=test123456" "$B/admin/login"
TOK=$(grep b3d_sid $C | awk "{print \$7}")

# browserless /download returns a page screenshot or the html; /function needs a
# specific shape. Use /content but WITH a selector wait on canvas - if it times out we
# learn the canvas never appeared, and the returned html shows what is on screen.
curl -s -m 280 -X POST -H "Content-Type: application/json" \
  -d "{\"url\":\"$B/\",\"setExtraHTTPHeaders\":{\"Cookie\":\"b3d_sid=$TOK\"},\"gotoOptions\":{\"waitUntil\":\"load\",\"timeout\":240000},\"waitForSelector\":{\"selector\":\"canvas\",\"timeout\":120000},\"rejectResourceTypes\":[\"image\"]}" \
  "http://127.0.0.1:9222/content" 2>&1 | head -c 500
echo
echo "--- (a 400/timeout here means the canvas never appeared) ---"