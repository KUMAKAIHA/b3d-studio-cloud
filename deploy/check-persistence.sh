#!/bin/bash
# Does the browser app keep state across a reload? If it is MEMFS-only, a refresh loses
# the loaded project - which is normal for this port but must be stated, not discovered
# by a user who lost work.
set -u
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"

ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no root@192.168.100.211 "bash -s" <<'REMOTE'
set -u
echo "=== filesystem backends referenced by the emitted js ==="
docker exec b3d-cloud sh -c 'strings /opt/b3d/www/bambustudio.js 2>/dev/null | grep -oE "IDBFS|MEMFS|PROXYFS|NODEFS" | sort | uniq -c'

echo
echo "=== does it reference indexedDB at all? ==="
docker exec b3d-cloud sh -c 'grep -c indexedDB /opt/b3d/www/bambustudio.js 2>/dev/null || true'

echo
echo "=== localStorage usage? ==="
docker exec b3d-cloud sh -c 'grep -c localStorage /opt/b3d/www/bambustudio.js 2>/dev/null || true'

echo
echo "=== the app writes where? (upload dir constant) ==="
docker exec b3d-cloud sh -c 'strings /opt/b3d/www/bambustudio.js 2>/dev/null | grep -oE "/tmp/[a-z]+|/home/web_user[a-z/]*" | sort -u | head -5'
REMOTE
