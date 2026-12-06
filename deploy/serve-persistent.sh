#!/bin/bash
# The earlier http.server died with its ssh session. Use docker on the build host:
# it survives the session and 211 can reach it on a published port.
set -u
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"
B=root@192.168.100.202

ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no $B '
set -u
docker rm -f ressrv >/dev/null 2>&1
docker run -d --name ressrv --restart no -p 8908:80 \
  -v /tmp:/usr/share/nginx/html:ro nginx:alpine >/dev/null 2>&1
sleep 3
docker ps --filter name=ressrv --format "{{.Names}} {{.Status}} {{.Ports}}"
echo "=== self check ==="
curl -s -o /dev/null -w "self=%{http_code} bytes=%{size_download}\n" http://127.0.0.1:8908/r.tgz
'
