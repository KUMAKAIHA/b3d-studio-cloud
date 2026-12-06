#!/bin/bash
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"
ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no root@192.168.100.211 "bash /opt/accept-b3dcloud.sh 2>&1 | tail -20"
