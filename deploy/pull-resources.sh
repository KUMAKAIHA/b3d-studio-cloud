#!/bin/bash
# 211 pulls the prepared tarball from 202 over HTTP and unpacks it into the site.
# Network facts: 202 does not trust 211 for ssh, but both reach each other over
# HTTP; the local Windows relay lost the file in a path mismatch.
set -u
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"
S=root@192.168.100.211

ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no $S '
set -u
cd /opt/b3d/www
echo "=== fetch ==="
curl -sL http://192.168.100.202:8907/r.tgz -o /tmp/r.tgz
ls -la /tmp/r.tgz
echo "=== unpack ==="
rm -rf resources
tar -xzf /tmp/r.tgz
du -sh resources
echo "=== pages ==="
ls resources/web | wc -l
ls resources/web | head -6
echo "=== the file that was 404ing ==="
ls -la resources/web/homepage3/home.html 2>/dev/null || echo MISSING
'
