#!/bin/bash
set -u
cd "C:/Users/Admin/Documents/deepseek-harness/default-workspace"
# single connection, all work inside it
ssh -i ./.secrets/forxshell -p 22022 -o StrictHostKeyChecking=no root@192.168.100.211 'bash /opt/accept-b3dcloud.sh 2>&1; echo "EXIT=$?"'
