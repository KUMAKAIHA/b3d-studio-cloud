#!/bin/bash
# Insert home-folder-sync.js before bambustudio.js. The real tag is
#   <script async src=bambustudio.js>
# so the earlier substitution (no "async") matched nothing. This one matches what is
# actually there, and puts the sync layer first WITHOUT async: it has to run and hook
# Module before the slicer starts.
set -u
C=b3d-adm

docker exec "$C" sh -c 'cp /opt/b3d/www/index.html /tmp/idx.bak'

docker exec "$C" sh -c "sed -i 's|<script async src=bambustudio.js>|<script src=home-folder-sync.js></script><script async src=bambustudio.js>|' /opt/b3d/www/index.html"

echo -n "  script order: "
docker exec "$C" sh -c 'grep -o "src=[a-z-]*\.js" /opt/b3d/www/index.html' | tr "\n" " "
echo

# Verify it is actually reachable once authenticated.
B=https://127.0.0.1:8098
HDR=$(curl -sk -m 25 -D - -o /dev/null -d "user=admin&pass=test123456" "$B/admin/login")
TOK=$(printf "%s" "$HDR" | grep -i "^set-cookie" | head -1 | tr ";" "\n" | grep "b3d_sid=" | cut -d= -f2 | tr -d "\r\n ")
curl -sk -m 20 -H "Cookie: b3d_sid=$TOK" -o /dev/null -w "  /home-folder-sync.js -> %{http_code} %{size_download}B\n" "$B/home-folder-sync.js"