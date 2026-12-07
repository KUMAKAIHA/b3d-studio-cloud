#!/bin/bash
# Render test that runs ON 202, using the chrome container there.
# 211 is deployment only; this is the machine that is allowed to open the app.
#
#   render-test-on-202.sh <url> [shots-dir]
set -u
URL="${1:?usage: render-test-on-202.sh <url> [shots-dir]}"
OUT="${2:-/opt/b3d/shots}"
mkdir -p "$OUT"

echo "=== chrome on 202 ==="
c=$(curl -s -m 5 -o /dev/null -w "%{http_code}" http://127.0.0.1:9222/json/version 2>/dev/null)
[ "$c" = "200" ] || { echo "  chrome endpoint is $c - start it with: docker run -d --name b3d-chrome -p 9222:3000 browserless/chrome:latest"; exit 1; }
curl -s -m 5 http://127.0.0.1:9222/json/version | grep -o '"Browser":"[^"]*"' | sed "s/^/  /"

echo
echo "=== opening $URL ==="
node_bin=$(command -v node || ls /root/.nvm/versions/node/*/bin/node 2>/dev/null | head -1)
[ -n "$node_bin" ] || { echo "  no node on 202"; exit 1; }
"$node_bin" /opt/render-202.mjs "$URL" "$OUT"
RC=$?
echo "  render-test rc=$RC"
exit "$RC"