#!/bin/bash
set -u
IMAGE=b3d-emsdk:6.0.10-55dfeab2e8aa
W=/opt/b3dwork
MOUNTS="-v /opt/b3dcache/ports:/emsdk/upstream/emscripten/cache/ports -v $W:/w -v $W/occt/prefix-7.6.0:/occt"
docker run --rm $MOUNTS -w /w/bgui "$IMAGE" bash -c '
touch build.ninja
echo "=== targets mentioning bambustudio ==="
ninja -t targets all 2>/dev/null | grep -i "bambustudio" | head -15
echo "=== default target ==="
ninja -t targets 2>/dev/null | head -3
echo "=== emcc link rule names ==="
grep -n "build bambustudio" build.ninja | head -5
'  2>&1 | tail -30
