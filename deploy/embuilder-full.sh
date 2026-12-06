#!/bin/bash
# Use the full emscripten ports pipeline: install headers+libs via the port
# system (which needs -pthread in the compile to pick the -mt cache key),
# then relink.
set -u
IMAGE=b3d-emsdk:6.0.10-55dfeab2e8aa
W=/opt/b3dwork
MOUNTS="-v /opt/b3dcache/ports:/emsdk/upstream/emscripten/cache/ports -v $W:/w -v $W/occt/prefix-7.6.0:/occt"

docker run --rm $MOUNTS -w /w/bgui "$IMAGE" bash -c '
set -u
SYS=/emsdk/upstream/emscripten/cache/sysroot/lib/wasm32-emscripten
INC=/emsdk/upstream/emscripten/cache/sysroot/include
touch build.ninja
echo "=== embuilder: full install of zlib+libpng (headers + libs) ==="
embuilder build zlib libpng 2>&1 | tail -6
echo "=== sysroot headers ==="
ls "$INC"/png.h "$INC"/zlib.h 2>&1
echo "=== sysroot libs ==="
ls -la "$SYS"/libpng*.a "$SYS"/libz*.a 2>&1
echo "=== try the exact link ==="
LINK=$(ninja -t commands bambustudio.html 2>/dev/null | tail -1)
eval "$LINK" > /tmp/lk.out 2>&1; RC=$?
if [ $RC -ne 0 ]; then echo "FAILED rc=$RC"; grep -E "error" /tmp/lk.out | head -8;
else echo "LINK OK"; ls -la bambustudio.html bambustudio.js bambustudio.wasm; fi
' 2>&1 | grep -v "^-- " | tail -25