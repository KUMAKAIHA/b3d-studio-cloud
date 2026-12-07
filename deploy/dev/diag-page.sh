#!/bin/bash
# Get the real page error. previous attempts guessed; this one reads the DOM and
# the loader state directly, which needs no special endpoint.
set -u
B=https://127.0.0.1:8098
C=/tmp/h.txt; rm -f $C
curl -sk -m 20 -c $C -o /dev/null -d "user=admin&pass=test123456" "$B/admin/login"
TOK=$(grep b3d_sid $C | awk "{print \$7}")

# /content returns the rendered DOM after the page settles. Look for what the shell
# writes when it fails, and for the loading overlay we added.
html=$(curl -s -m 240 -X POST -H "Content-Type: application/json" \
  -d "{\"url\":\"$B/\",\"setExtraHTTPHeaders\":{\"Cookie\":\"b3d_sid=$TOK\"},\"gotoOptions\":{\"waitUntil\":\"domcontentloaded\",\"timeout\":150000},\"waitFor\":60000}" \
  "http://127.0.0.1:9222/content" 2>/dev/null)
echo "  bytes: $(printf "%s" "$html" | wc -c)"
echo "  has our loader (#b3d-load): $(printf "%s" "$html" | grep -c "b3d-load")"
echo "  has sign-in button:         $(printf "%s" "$html" | grep -c "b3d-signin")"
echo "  emscripten status text:     $(printf "%s" "$html" | grep -oE "(Downloading|Running|Preparing)[^<]{0,40}" | head -2 | tr "\n" " ")"
echo "  canvas tags:                $(printf "%s" "$html" | grep -o "<canvas" | wc -l)"

echo
echo "=== is the login bridge actually reachable when the page asks for it? ==="
curl -sk -m 30 -b $C -o /dev/null -w "  /b3d-login-bridge.js -> %{http_code} %{size_download}B\n" "$B/b3d-login-bridge.js"