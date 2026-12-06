#!/bin/bash
# Print exactly what the compile did, and whether the object even contains the
# wrap symbols that should keep the table alive.
set -u
IMAGE=b3d-emsdk:6.0.10-55dfeab2e8aa
W=/opt/b3dwork
MOUNTS="-v /opt/b3dcache/ports:/emsdk/upstream/emscripten/cache/ports -v $W:/w -v $W/occt/prefix-7.6.0:/occt"

docker run --rm $MOUNTS -w /w/bgui "$IMAGE" bash -c '
set -u
touch build.ninja
OBJ=slic3r/CMakeFiles/libslic3r_gui.dir/w/browser-port/browser-build/printer-link/lan_printer_agent.cpp.o
CC=$(ninja -t commands "$OBJ" 2>/dev/null | tail -1)
echo "=== compile command (first 300 chars) ==="
printf "%s" "$CC" | head -c 300; echo
echo "=== output path in the command ==="
printf "%s" "$CC" | grep -o "\-o [^ ]*" | head -2
echo "=== run it verbosely ==="
rm -f "$OBJ"
eval "$CC" > /tmp/cc.log 2>&1; echo "rc=$?"
tail -5 /tmp/cc.log
echo "=== object exists? ==="
ls -la "$OBJ" 2>&1
echo "=== wrap symbols present? ==="
nm "$OBJ" 2>/dev/null | grep -c "__wrap_dlsym"
echo "=== total symbols ==="
nm "$OBJ" 2>/dev/null | wc -l
echo "=== any cloud string? ==="
strings "$OBJ" | grep -c "b3d_cloud"
' 2>&1 | tail -22
