#!/bin/bash
set -u
B=https://127.0.0.1:8146
# Extract with awk on the field after "b3d_sid=" - the previous sed pattern silently
# produced an empty string, which looked like "login did not set a cookie" but was a
# quoting problem in my own parser.
HDR=$(curl -sk -m 25 -D - -o /dev/null -d "user=admin&pass=b3d2026admin" "$B/admin/login")
TOK=$(printf "%s" "$HDR" | grep -i "^set-cookie" | head -1 | tr ";" "\n" | grep "b3d_sid=" | cut -d= -f2 | tr -d "\r\n ")
echo "  token length: ${#TOK}"
if [ "${#TOK}" -lt 32 ]; then echo "  header was:"; printf "%s\n" "$HDR" | head -3; exit 1; fi
echo "  /admin with cookie: $(curl -sk -m 20 -H "Cookie: b3d_sid=$TOK" -o /dev/null -w "%{http_code}" "$B/admin")"
echo "  / with cookie:      $(curl -sk -m 90 -H "Cookie: b3d_sid=$TOK" -o /dev/null -w "%{http_code} %{size_download}B" "$B/")"
B3D_TOK="$TOK" B3D_TARGET="https://192.168.100.211:8146/" \
  "C:/Users/Administrator/.dsh/dsh-runtimes/dsh-primary-runtime/dependencies/node/bin/node.exe" \
  "C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dcloud/deploy/dev/diag-target.mjs" 2>&1 | grep -viE "devtools|warning" | tail -8