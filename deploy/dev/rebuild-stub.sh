#!/bin/bash
# Incrementally rebuild ONLY the patched network stub and relink the wasm GUI.
#
# The tree was produced inside b3d-emsdk with two mounts that ninja baked into
# its absolute paths:
#   /opt/b3dwork -> /w        (sources, objects, build dir)
#   /opt/b3dwork/occt/prefix-7.6.0 -> /occt   (OCCT; CMakeCache has OCCT_PREFIX=/occt)
# Without the second one cmake re-runs and fails with
#   Could not find a package configuration file provided by "OpenCASCADE"
set -u
IMAGE=b3d-emsdk:6.0.10-55dfeab2e8aa
W=/opt/b3dwork
OBJ=slic3r/CMakeFiles/libslic3r_gui.dir/w/browser-port/browser-build/printer-link/lan_printer_agent.cpp.o
PORTS="-v /opt/b3dcache/ports:/emsdk/upstream/emscripten/cache/ports"
MOUNTS="$PORTS -v $W:/w -v $W/occt/prefix-7.6.0:/occt"

echo "=== recompile stub object ==="
docker run --rm $MOUNTS -w /w/bgui "$IMAGE" bash -c "ninja -j6 $OBJ 2>&1 | tail -30"
echo "compile rc=$?"

echo "=== relink wasm ==="
docker run --rm $MOUNTS -w /w/bgui "$IMAGE" bash -c "ninja -j6 bambustudio.js 2>&1 | tail -25"
echo "link rc=$?"

ls -la "$W/bgui/bambustudio.wasm" "$W/bgui/bambustudio.js" 2>&1
