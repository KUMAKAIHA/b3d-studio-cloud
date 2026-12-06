#!/bin/bash
# Add the login bridge to the served page. The wasm bundle is untouched; this is
# one script tag, which is exactly what lets us avoid a rebuild.
set -eu
HTML=/opt/b3d/www/index.html
if grep -q 'b3d-login-bridge.js' "$HTML"; then
  echo "already injected"
else
  # insert right after <body ...> so it runs before the wasm module does
  sed -i 's#<body\([^>]*\)>#<body\1><script src=b3d-login-bridge.js></script>#' "$HTML"
  echo injected
fi
grep -o 'b3d-login-bridge[^>]*' "$HTML" | head -2
curl -sk -o /dev/null -w 'bridge=%{http_code}\n' https://127.0.0.1:8100/b3d-login-bridge.js
