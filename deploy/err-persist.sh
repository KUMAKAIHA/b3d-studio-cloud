#!/bin/bash
# Write the link log into the mounted work dir so it survives the container.
set -u
IMAGE=b3d-emsdk:6.0.10-55dfeab2e8aa
W=/opt/b3dwork
MOUNTS="-v /opt/b3dcache/ports:/emsdk/upstream/emscripten/cache/ports -v $W:/w -v $W/occt/prefix-7.6.0:/occt"

docker run --rm $MOUNTS -w /w/bgui "$IMAGE" bash -c '
set -u
touch build.ninja
OUT=/w/mylibs
LINK=$(ninja -t commands bambustudio.html 2>/dev/null | tail -1)
LINK=$(printf %s "$LINK" | sed "s#/w/ow/prefix-mt/lib/opencv4/3rdparty/liblibpng.a##g")
LINK=$(printf %s "$LINK" | sed "s#-o bambustudio.wasm#-o bambustudio.wasm $OUT/libpng.a $OUT/libz.a#")
eval "$LINK" > /w/link.log 2>&1
echo "rc=$?"
' 2>&1 | tail -3

echo "=== errors ==="
ssh_show() { :; }
grep -E "error" /opt/b3dwork/link.log 2>/dev/null | head -10 || echo "no log"
