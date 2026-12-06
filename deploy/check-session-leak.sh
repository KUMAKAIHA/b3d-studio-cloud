#!/bin/bash
# Session dirs accumulate (21 and growing). Size is trivial (636 KB) but the question is
# whether an old dir leaks anything to the next visitor. Two things matter:
#   1. can a new session read an old dir's contents? (it should never touch it now that
#      slots are only taken when missing-or-empty)
#   2. does an old dir hold anything sensitive in clear?
set -u
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"

ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no root@192.168.100.211 "bash -s" <<'REMOTE'
set -u
echo "=== what is in a session dir ==="
docker exec b3d-cloud sh -c 'find /var/lib/b3d/agents/s000001 -type f -exec ls -la {} \; 2>/dev/null | head -5'

echo
echo "=== is the conf plaintext or opaque? ==="
docker exec b3d-cloud sh -c 'cat /var/lib/b3d/agents/s000001/BambuNetworkEngine.conf 2>/dev/null | od -c | head -3'

echo
echo "=== do the encrypted logs reveal structure? ==="
docker exec b3d-cloud sh -c 'head -c 32 /var/lib/b3d/agents/s000001/log/log/*.enc 2>/dev/null | od -c | head -2'

echo
echo "=== can a fresh session see any old dir? (it should only take a free slot) ==="
echo "  current highest slot:"
docker exec b3d-cloud sh -c 'ls /var/lib/b3d/agents | sort | tail -1'

echo
echo "=== total footprint ==="
docker exec b3d-cloud sh -c 'du -sh /var/lib/b3d/agents 2>/dev/null; ls /var/lib/b3d/agents | wc -l'
REMOTE
