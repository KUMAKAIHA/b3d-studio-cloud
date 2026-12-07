#!/bin/bash
set -u
cd "C:/Users/Admin/Documents/deepseek-harness/default-workspace"
K=./.secrets/forxshell
R=$(sha256sum b3dcloud/deploy/switch-to-release.sh | cut -d" " -f1)
echo "  repo switch:     $R"
R2=$(sha256sum b3dcloud/deploy/accept-b3dcloud.sh | cut -d" " -f1)
echo "  repo accept-b3d: $R2"

ssh -i "$K" -p 22022 -o StrictHostKeyChecking=no root@192.168.100.211 "bash -s" <<'REMOTE'
D=$(sha256sum /opt/switch-to-release.sh 2>/dev/null | cut -d" " -f1)
echo "  deployed switch: $D"
D2=$(sha256sum /opt/accept-b3dcloud.sh 2>/dev/null | cut -d" " -f1)
echo "  deployed accept: $D2"
echo
echo "=== candidate port 8142 ==="
ss -tln 2>/dev/null | grep ":8142 " >/dev/null && echo "  occupied" || echo "  free"
echo "=== disk ==="
df -h / | tail -1
REMOTE