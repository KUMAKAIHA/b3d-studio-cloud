#!/bin/bash
# Recompile the patched stub and relink, using the exact command lines recorded
# in build.ninja, and never letting ninja re-run cmake.
#
# Why: adding a file into printer-link/ changed a globbed dir, so ninja marked
# build.ninja stale and reconfigured; that reconfigure fails in this container
# (PNG::PNG imported target has no location). We only need two commands.
set -u
IMAGE=b3d-emsdk:6.0.10-55dfeab2e8aa
W=/opt/b3dwork
MOUNTS="-v /opt/b3dcache/ports:/emsdk/upstream/emscripten/cache/ports -v $W:/w -v $W/occt/prefix-7.6.0:/occt"

docker run --rm $MOUNTS -w /w/bgui "$IMAGE" bash -c '
set -u
OBJ=slic3r/CMakeFiles/libslic3r_gui.dir/w/browser-port/browser-build/printer-link/lan_printer_agent.cpp.o

# 1) freeze the build: stop ninja from regenerating build.ninja
touch build.ninja

# 2) compile just the stub, with the recorded flags
CC=$(ninja -t commands "$OBJ" 2>/dev/null | tail -1)
if [ -z "$CC" ]; then echo "FAIL: no compile command"; exit 1; fi
echo "=== compiling stub ==="
rm -f "$OBJ"
eval "$CC" 2>&1 | tail -25
[ -f "$OBJ" ] || { echo "FAIL: object not produced"; exit 1; }
echo "object: $(ls -la "$OBJ" | awk "{print \$5}") bytes"

# 3) relink: the link command for bambustudio.js
LINK=$(ninja -t commands bambustudio.js 2>/dev/null | tail -1)
if [ -z "$LINK" ]; then echo "FAIL: no link command"; exit 1; fi
echo "=== relinking ==="
eval "$LINK" 2>&1 | tail -20
echo "=== result ==="
ls -la bambustudio.wasm bambustudio.js
' 2>&1 | grep -vE '^\[|^-- ' | tail -45
