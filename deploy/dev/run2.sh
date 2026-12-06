#!/bin/bash
set -u
export MSYS_NO_PATHCONV=1
KEY='C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell'
REMOTE='bash /opt/accept-b3dcloud.sh > /tmp/acc.out 2>&1; echo rc=$? >> /tmp/acc.out'
ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no root@192.168.100.211 "$REMOTE"
echo "--- fetched separately ---"
ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no root@192.168.100.211 "cat /tmp/acc.out"
