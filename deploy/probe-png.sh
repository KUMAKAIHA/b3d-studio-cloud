#!/bin/bash
# The recorded link line references a libpng variant that this container no
# longer has (the cache was populated by a full build). Find what IS there.
set -u
IMAGE=b3d-emsdk:6.0.10-55dfeab2e8aa
W=/opt/b3dwork
MOUNTS="-v /opt/b3dcache/ports:/emsdk/upstream/emscripten/cache/ports -v $W:/w -v $W/occt/prefix-7.6.0:/occt"

docker run --rm $MOUNTS -w /w/bgui "$IMAGE" bash -c '
echo "=== sysroot libpng ==="
ls -la /emsdk/upstream/emscripten/cache/sysroot/lib/wasm32-emscripten/ 2>/dev/null | grep -i png
echo "=== any libpng in the image ==="
find /emsdk -name "libpng*" 2>/dev/null | head -10
echo "=== was it ever there? (ports cache) ==="
ls -la /emsdk/upstream/emscripten/cache/ports/ 2>/dev/null | head -10
' 2>&1 | tail -25
