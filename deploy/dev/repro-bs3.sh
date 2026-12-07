#!/bin/bash
# Capture what bundle-server.sh actually says when its output is redirected.
set -u
PORT=8140
export PORT
echo "=== with stdout+stderr captured to a file ==="
bash /opt/bundle-server.sh start >/tmp/bs.out 2>/tmp/bs.err
RC=$?
echo "  rc=$RC"
echo "  --- stdout ---"; sed "s/^/  /" /tmp/bs.out | head -6
echo "  --- stderr ---"; sed "s/^/  /" /tmp/bs.err | head -6