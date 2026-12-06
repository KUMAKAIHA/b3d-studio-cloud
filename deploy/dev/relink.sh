#!/bin/bash
# Recompile the patched stub + relink bambustudio.html, without letting ninja
# regenerate CMake (which fails in this container on PNG::PNG).
set -u
IMAGE=b3d-emsdk:6.0.10-55dfeab2e8aa
W=/opt/b3dwork
MOUNTS="-v /opt/b3dcache/ports:/emsdk/upstream/emscripten/cache/ports -v $W:/w -v $W/occt/prefix-7.6.0:/occt"

docker run --rm $MOUNTS -w /w/bgui "$IMAGE" bash -c '
set -u
OBJ=slic3r/CMakeFiles/libslic3r_gui.dir/w/browser-port/browser-build/printer-link/lan_printer_agent.cpp.o
touch build.ninja          # freeze the graph

echo "=== compile stub ==="
CC=$(ninja -t commands "$OBJ" 2>/dev/null | tail -1)
rm -f "$OBJ"
eval "$CC" 2>&1 | tail -15
[ -f "$OBJ" ] || { echo "FAIL: no object"; exit 1; }
echo "object ok: $(stat -c%s "$OBJ") bytes"

echo "=== archive libslic3r_gui (the stub lives inside it) ==="
AR=$(ninja -t commands slic3r/liblibslic3r_gui.a 2>/dev/null | tail -1)
echo "ar cmd: $(echo "$AR" | head -c 120)"
eval "$AR" 2>&1 | tail -8 || true
ls -la slic3r/liblibslic3r_gui.a

echo "=== relink bambustudio.html ==="
LINK=$(ninja -t commands bambustudio.html 2>/dev/null | tail -1)
echo "link cmd bytes: $(printf %s "$LINK" | wc -c)"
eval "$LINK" 2>&1 | tail -20
echo "=== outputs ==="
ls -la bambustudio.html bambustudio.js bambustudio.wasm 2>&1
' 2>&1 | tail -40
