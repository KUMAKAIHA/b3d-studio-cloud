#!/bin/bash
# 202 -> 211 directly over the network (no local relay), then unpack into the site.
# The earlier attempt lost the file because the local /tmp path did not match the
# Windows temp dir scp actually used.
set -u
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"

echo "=== does 202 have a key that can reach 211? ==="
ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no root@192.168.100.202 \
  "ssh -p 22022 -o StrictHostKeyChecking=no -o BatchMode=yes -o ConnectTimeout=5 root@192.168.100.211 'echo PEER-OK' 2>&1 | tail -1"

echo
echo "=== if not, base64 over the ssh we already have ==="
ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no root@192.168.100.202 \
  "cd /opt/b3dwork/bgui && tar -czf - resources 2>/dev/null | base64 -w0 > /tmp/res.b64 && ls -la /tmp/res.b64"
