#!/bin/bash
# The object is LLVM bitcode (LTO), so nm shows nothing. Use the right tools.
set -u
IMAGE=b3d-emsdk:6.0.10-55dfeab2e8aa
W=/opt/b3dwork
MOUNTS="-v /opt/b3dcache/ports:/emsdk/upstream/emscripten/cache/ports -v $W:/w -v $W/occt/prefix-7.6.0:/occt"

docker run --rm $MOUNTS -w /w/bgui "$IMAGE" bash -c '
set -u
OBJ=slic3r/CMakeFiles/libslic3r_gui.dir/w/browser-port/browser-build/printer-link/lan_printer_agent.cpp.o
echo "=== file type ==="
file "$OBJ"
head -c 8 "$OBJ" | xxd | head -1

echo "=== symbols via llvm-nm (handles bitcode) ==="
/emsdk/upstream/bin/llvm-nm "$OBJ" 2>/dev/null | grep -c "b3d_cloud" || echo 0
echo "--- sample ---"
/emsdk/upstream/bin/llvm-nm "$OBJ" 2>/dev/null | grep "b3d_cloud" | head -5

echo "=== wrap symbols ==="
/emsdk/upstream/bin/llvm-nm "$OBJ" 2>/dev/null | grep -c "__wrap_dlsym" || echo 0

echo "=== total ==="
/emsdk/upstream/bin/llvm-nm "$OBJ" 2>/dev/null | wc -l
' 2>&1 | tail -18
