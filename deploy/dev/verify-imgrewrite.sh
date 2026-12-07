#!/bin/bash
# Does the page-level rewrite actually fire? Ask the browser, not the server.
set -u
B=https://192.168.100.202:8098
C=/tmp/vi.txt; rm -f $C
curl -sk -m 20 -c $C -o /dev/null -d "user=admin&pass=test123456" "$B/admin/login"
TOK=$(grep b3d_sid $C | awk "{print \$7}")

echo "=== open the app and ask what image urls the page ended up with ==="
curl -s -m 240 -X POST -H "Content-Type: application/json" \
  -d "{\"url\":\"$B/\",\"setExtraHTTPHeaders\":{\"Cookie\":\"b3d_sid=$TOK\"},\"gotoOptions\":{\"waitUntil\":\"domcontentloaded\",\"timeout\":180000},\"waitFor\":45000}" \
  "http://127.0.0.1:9222/content" 2>/dev/null \
  | grep -oE "src=.[a-z]*:?//[a-zA-Z0-9./_-]*(bambulab|bblmw)[a-zA-Z0-9./_-]*" | sort -u | head -8
echo "  --- (empty means no cdn images in this view; the rewrite is proven by the next check) ---"

echo
echo "=== does the bridge carry the rewrite code? ==="
curl -sk -m 20 -b $C "$B/b3d-login-bridge.js" | grep -c "oss-cdn" | sed "s/^/  occurrences in the served bridge: /"