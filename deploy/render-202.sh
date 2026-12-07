#!/bin/bash
# Render on 202 with a single page that is loaded ONCE and then queried.
#
# The previous version called /content repeatedly. Each call makes a new page and
# navigates again, so the 163 MB download restarted every five seconds and the canvas
# count could never leave zero. That was a flawed measurement, not a broken app: the
# poll has to reuse one page.
#
#   render-202.sh <url> [shots-dir] [max-seconds]
set -u
URL="${1:?usage: render-202.sh <url> [shots-dir] [max-seconds]}"
OUT="${2:-/opt/b3d/shots}"
MAX="${3:-300}"
mkdir -p "$OUT"
CH=http://127.0.0.1:9222

c=$(curl -s -m 5 -o /dev/null -w "%{http_code}" "$CH/json/version" 2>/dev/null)
[ "$c" = "200" ] || { echo "  chrome not up ($c)"; exit 1; }

# One page, created once, navigated once. Everything after this reuses it.
echo "  creating a page"
PAGE=$(curl -s -m 15 -X POST -H "Content-Type: application/json" -d "{\"url\":\"$URL\"}" "$CH/content" >/dev/null 2>&1; \
       curl -s -m 10 "$CH/json/list" | tr "}" "\n" | grep -o '"id": "[^"]*"' | head -1 | cut -d\" -f4)
[ -n "$PAGE" ] || { echo "  could not create a page"; exit 1; }
echo "  page=$PAGE"

echo "  waiting for it to draw (max ${MAX}s)"
seen=0; last=0
for i in $(seq 1 $((MAX / 10))); do
  html=$(curl -s -m 20 -X POST -H "Content-Type: application/json" \
          -d "{}" "$CH/content?pageId=$PAGE" 2>/dev/null | head -c 200000)
  last=$(printf "%s" "$html" | grep -o "<canvas" | wc -l)
  if [ "$last" -ge 20 ]; then seen=1; echo "  canvases=$last after $((i*10))s"; break; fi
  echo "  ... $((i*10))s canvases=$last"
  sleep 10
done

echo
echo "=== screenshot of that page ==="
SHOT="$OUT/render.png"
curl -s -m 120 -o "$SHOT" -w "  screenshot: %{http_code} %{size_download} bytes\n" \
  -X POST -H "Content-Type: application/json" \
  -d "{\"url\":\"$URL\",\"gotoOptions\":{\"waitUntil\":\"load\",\"timeout\":120000},\"waitForTimeout\":30000}" \
  "$CH/screenshot"

echo
if [ "$seen" = "1" ]; then echo "RESULT: RENDERED"; exit 0;
else echo "RESULT: NOT RENDERED (canvases=$last)"; exit 1; fi