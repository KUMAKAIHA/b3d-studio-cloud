#!/bin/bash
# The only real 404 left in the access log was /favicon.ico. The build output has
# no icon at the site root, though BambuStudio ships several.
set -u
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"
B=root@192.168.100.202
S=root@192.168.100.211

echo "=== copy the official icon from the build tree ==="
ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no $B \
  "ls -la /opt/b3dwork/bambu/resources/images/BambuStudio.ico && cp -f /opt/b3dwork/bambu/resources/images/BambuStudio.ico /opt/b3dwork/bgui/favicon.ico && ls -la /opt/b3dwork/bgui/favicon.ico"
