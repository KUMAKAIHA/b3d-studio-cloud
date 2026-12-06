#!/bin/bash
# Path B depends on Bambu's sign-in page honouring a redirect target. Find out what
# the real page expects instead of guessing a parameter name.
set -u
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"
S=root@192.168.100.211

ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no $S "bash -s" <<'REMOTE'
set -u
echo "=== what does the app itself use as the sign-in URL? ==="
docker exec b3d-cloud sh -c 'strings /opt/b3d/plugin/libbambu_networking.so 2>/dev/null | grep -iE "sign-in|redirect_url|redirect_uri|/signin" | head -12'

echo
echo "=== does the plugin build a login command with a url? ==="
docker exec b3d-cloud sh -c 'strings /opt/b3d/plugin/libbambu_networking.so 2>/dev/null | grep -iE "localhost|13618|callback" | head -8'
REMOTE
