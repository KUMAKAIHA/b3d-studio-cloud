#!/bin/bash
# /cloud-login/ returned 404 + "not found" from login.mjs, meaning nginx DID
# strip the prefix and reach the server, but the server saw a path it does not
# handle. Inspect what it actually received, then correct whichever side is
# wrong.
set -u
CONF=/etc/nginx/sites-available/b3d

echo "=== current block ==="
grep -A10 'location \^~ /cloud-login/' "$CONF" | head -12

echo "=== what does login.mjs see? (add a probe log) ==="
tail -5 /opt/b3d/log/login.log 2>/dev/null

echo "=== direct to the server, no nginx ==="
curl -s http://127.0.0.1:13618/status; echo
curl -s http://127.0.0.1:13618/get_localhost_url; echo

echo "=== through nginx ==="
curl -sk "https://127.0.0.1:8100/cloud-login/status"; echo
