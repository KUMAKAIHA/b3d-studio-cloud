#!/bin/bash
# Reproduce the switch environment exactly and print the real return code of the
# bundle-server call. Written as a file so nothing is mangled by shell quoting.
set -u
PORT="${PORT:-8140}"
SRV=8903
echo "  PORT=$PORT SRV=$SRV"
echo "=== call it the way switch does ==="
bash /opt/bundle-server.sh start >/dev/null 2>&1
RC=$?
echo "  rc=$RC"
if [ "$RC" != "0" ]; then echo "  -> switch would ABORT here"; else echo "  -> switch would continue"; fi