#!/bin/bash
# How many agentd children does ONE page load create? Two bridges each open their
# own websocket, and the gateway forks per connection - so the answer should be 2
# if both are active, which means double the memory per user for no benefit.
set -u
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"
S=root@192.168.100.211

echo "=== baseline (idle) ==="
ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no $S \
  "docker exec b3d-cloud sh -c 'pgrep -c b3d-agentd; ls /var/lib/b3d/agents 2>/dev/null | wc -l'"

echo
echo "=== open the page in a real browser, then count ==="
node "C:/Users/Admin/Documents/deepseek-harness/default-workspace/b3dcloud/deploy/open-page.mjs" 2>&1 | tail -4

sleep 2
echo
echo "=== during (children + session dirs) ==="
ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no $S \
  "docker exec b3d-cloud sh -c 'pgrep -c b3d-agentd; ls /var/lib/b3d/agents 2>/dev/null | tail -4; ls /var/lib/b3d/agents 2>/dev/null | wc -l'"
