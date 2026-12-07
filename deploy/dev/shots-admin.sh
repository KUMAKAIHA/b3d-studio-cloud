#!/bin/bash
# Screenshot the login page, the admin panel, and the app after signing in.
set -u
B=https://127.0.0.1:8098
C=/tmp/ck3.txt
O=/opt/b3d/shots
mkdir -p $O; rm -f $C

shot() {
  curl -s -m 180 -o "$2" -w "  $1 -> %{http_code} %{size_download}B\n" -X POST \
    -H "Content-Type: application/json" \
    -d "{\"url\":\"$3\",\"gotoOptions\":{\"waitUntil\":\"domcontentloaded\",\"timeout\":120000},\"waitFor\":$4}" \
    "http://127.0.0.1:9222/screenshot"
}

echo "=== login page ==="
shot login "$O/login.png" "$B/login" 2500

echo "=== sign in ==="
curl -sk -m 20 -c $C -o /dev/null -d "user=admin&pass=test123456" "$B/admin/login"

echo "=== admin panel ==="
TOK=$(grep b3d_sid $C | awk "{print \$7}")
shot panel "$O/panel.png" "$B/admin" 3500

echo "=== app after login (needs the cookie, so pass it as a header) ==="
curl -s -m 240 -o "$O/app.png" -w "  app -> %{http_code} %{size_download}B\n" -X POST \
  -H "Content-Type: application/json" \
  -d "{\"url\":\"$B/\",\"setExtraHTTPHeaders\":{\"Cookie\":\"b3d_sid=$TOK\"},\"gotoOptions\":{\"waitUntil\":\"domcontentloaded\",\"timeout\":180000},\"waitFor\":45000}" \
  "http://127.0.0.1:9222/screenshot"

ls -la $O/*.png 2>/dev/null | awk "{print \"  \", \$5, \$9}"