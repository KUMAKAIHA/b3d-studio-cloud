#!/bin/bash
# The patched stub object has our code (2 string hits) but exports no b3d_cloud
# symbols. Find out why: is it static/inlined, or did the compile silently use
# the old source?
set -u
IMAGE=b3d-emsdk:6.0.10-55dfeab2e8aa
W=/opt/b3dwork
MOUNTS="-v /opt/b3dcache/ports:/emsdk/upstream/emscripten/cache/ports -v $W:/w -v $W/occt/prefix-7.6.0:/occt"

docker run --rm $MOUNTS -w /w/bgui "$IMAGE" bash -c '
set -u
OBJ=slic3r/CMakeFiles/libslic3r_gui.dir/w/browser-port/browser-build/printer-link/lan_printer_agent.cpp.o
SRC=/w/browser-port/browser-build/printer-link/lan_printer_agent.cpp

echo "=== source the object was built from ==="
ls -la "$SRC"
grep -c "b3d_cloud_connect_server" "$SRC"
echo "=== timestamp compare ==="
stat -c "%y %n" "$SRC" "$OBJ"

echo "=== all symbols mentioning cloud in the object ==="
nm "$OBJ" 2>/dev/null | grep -i cloud | head -12
echo "count: $(nm "$OBJ" 2>/dev/null | grep -ci cloud)"

echo "=== what the strings are ==="
strings "$OBJ" | grep -i "b3d_cloud\|cloud_call" | head -6

echo "=== does the object reference the agent_calls table? ==="
nm "$OBJ" 2>/dev/null | grep -i "agent_calls" | head -4
' 2>&1 | tail -30
