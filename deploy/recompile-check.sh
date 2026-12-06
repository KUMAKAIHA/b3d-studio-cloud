#!/bin/bash
# Recompile the stub with extern "C" cloud symbols and confirm they survive into
# the object before touching the link.
set -u
IMAGE=b3d-emsdk:6.0.10-55dfeab2e8aa
W=/opt/b3dwork
MOUNTS="-v /opt/b3dcache/ports:/emsdk/upstream/emscripten/cache/ports -v $W:/w -v $W/occt/prefix-7.6.0:/occt"

cp /tmp/lan_printer_agent.cpp /opt/b3dwork/browser-port/browser-build/printer-link/ 2>/dev/null || true

docker run --rm $MOUNTS -w /w/bgui "$IMAGE" bash -c '
set -u
touch build.ninja
OBJ=slic3r/CMakeFiles/libslic3r_gui.dir/w/browser-port/browser-build/printer-link/lan_printer_agent.cpp.o
CC=$(ninja -t commands "$OBJ" 2>/dev/null | tail -1)
echo "=== recompile ==="
rm -f "$OBJ"
eval "$CC" > /tmp/cc.log 2>&1
if [ ! -f "$OBJ" ]; then echo "COMPILE FAILED"; tail -20 /tmp/cc.log; exit 1; fi
echo "object: $(stat -c%s "$OBJ") bytes"

echo "=== cloud symbols in the object (was 0) ==="
nm "$OBJ" 2>/dev/null | grep -c "b3d_cloud" || echo 0
echo "=== are they external (T) not local (t)? ==="
nm "$OBJ" 2>/dev/null | grep " b3d_cloud_connect_server" | head -2
' 2>&1 | tail -15
