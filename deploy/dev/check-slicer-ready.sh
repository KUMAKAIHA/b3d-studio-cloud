#!/bin/bash
# Slicing is the actual use case. The engine lives inside the wasm module, so check
# the module carries it rather than assuming the GUI implies it.
set -u
KEY="C:/Users/Admin/Documents/deepseek-harness/default-workspace/.secrets/forxshell"

ssh -i "$KEY" -p 22022 -o StrictHostKeyChecking=no root@192.168.100.211 "bash -s" <<'REMOTE'
set -u
W=/opt/b3d/www
echo "=== module size (the slicer is the bulk of it) ==="
ls -la $W/bambustudio.wasm | awk '{print "  " $5 " bytes"}'

echo
echo "=== does the module carry slicing symbols? ==="
for s in slic3r GCode GCodeGenerator PrintConfig SLAPrint TriangleMesh; do
  n=$(strings $W/bambustudio.wasm 2>/dev/null | grep -c "$s" || true)
  printf "  %-18s %s\n" "$s" "$n"
done

echo
echo "=== the profiles the slicer needs ==="
ls $W/resources/profiles 2>/dev/null | head -4
echo "  vendor bundles:"
ls $W/resources/b3d-bundle 2>/dev/null | head -4

echo
echo "=== a slice would need a plate; is the render pipeline alive? ==="
docker exec b3d-cloud sh -c 'echo "  agentd=$(pgrep -c b3d-agentd)"'
curl -sk -o /dev/null -w "  app=%{http_code}\n" https://127.0.0.1:8140/
REMOTE
