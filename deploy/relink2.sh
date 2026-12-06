#!/bin/bash
# Replace just the one object inside libslic3r_gui.a, then relink.
#
# The previous attempt ran ninja's archive command, which begins with
# "cmake -E rm -f <lib>" and then rebuilds from scratch; piping it through tail
# killed it mid-way and left a truncated archive. ar r (replace) is the right
# tool: it swaps a single member and leaves the other 2 GB alone.
set -u
IMAGE=b3d-emsdk:6.0.10-55dfeab2e8aa
W=/opt/b3dwork
MOUNTS="-v /opt/b3dcache/ports:/emsdk/upstream/emscripten/cache/ports -v $W:/w -v $W/occt/prefix-7.6.0:/occt"

docker run --rm $MOUNTS -w /w/bgui "$IMAGE" bash -c '
set -u
OBJ=slic3r/CMakeFiles/libslic3r_gui.dir/w/browser-port/browser-build/printer-link/lan_printer_agent.cpp.o
LIB=slic3r/liblibslic3r_gui.a
touch build.ninja

echo "=== verify the archive survived ==="
ls -la "$LIB"
/emsdk/upstream/emscripten/emar t "$LIB" 2>/dev/null | grep -c lan_printer || echo "0 stub members"

echo "=== replace the stub member ==="
cd "$(dirname "$OBJ")" >/dev/null 2>&1 || true
cd /w/bgui
/emsdk/upstream/emscripten/emar r "$LIB" "$OBJ" 2>&1 | tail -5
echo "archive members now: $(/emsdk/upstream/emscripten/emar t "$LIB" 2>/dev/null | wc -l)"

echo "=== missing libpng workaround ==="
ls -la /emsdk/upstream/emscripten/cache/sysroot/lib/wasm32-emscripten/libpng* 2>/dev/null | head -5
' 2>&1 | tail -20
