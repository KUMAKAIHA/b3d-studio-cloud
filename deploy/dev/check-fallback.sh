#!/bin/bash
# Distinguish a real 200 from nginx's try_files fallback to index.html.
set -u
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"
H=root@192.168.100.211

ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no $H "
echo '=== requested page: first 100 bytes of the BODY ==='
curl -sk https://127.0.0.1:8140/resources/web/homepage3/home.html | head -c 100
echo
echo '=== headers ==='
curl -skI https://127.0.0.1:8140/resources/web/homepage3/home.html | grep -iE 'content-type|content-length|HTTP/'
echo
echo '=== a definitely-missing file behaves the same way? ==='
curl -sk -o /dev/null -w 'missing=%{http_code} bytes=%{size_download}\n' https://127.0.0.1:8140/nothing-really-here-xyz
echo
echo '=== so: is the 200 the file, or index.html? ==='
curl -sk https://127.0.0.1:8140/nothing-really-here-xyz | head -c 60
"
