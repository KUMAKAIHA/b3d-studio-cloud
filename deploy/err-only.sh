#!/bin/bash
# Print ONLY the first error lines from the link, not the 8 KB command echo.
set -u
IMAGE=b3d-emsdk:6.0.10-55dfeab2e8aa
W=/opt/b3dwork
MOUNTS="-v /opt/b3dcache/ports:/emsdk/upstream/emscripten/cache/ports -v $W:/w -v $W/occt/prefix-7.6.0:/occt"

docker run --rm $MOUNTS -w /w/bgui "$IMAGE" bash -c '
set -u
SYS=/emsdk/upstream/emscripten/cache/sysroot/lib/wasm32-emscripten
touch build.ninja
embuilder build zlib libpng >/dev/null 2>&1
for base in libpng libz; do
  for suf in -mt -mt-legacysjlj -mt-debug -mt-legacysjlj-debug; do
    ln -sf "$SYS/$base.a" "$SYS/$base$suf.a"
  done
done
LINK=$(ninja -t commands bambustudio.html 2>/dev/null | tail -1)
LINK=$(printf %s "$LINK" | sed "s#/w/ow/prefix-mt/lib/opencv4/3rdparty/liblibpng.a##g")
eval "$LINK" > /tmp/lk.out 2>&1
echo "=== wasm-ld errors only ==="
grep -E "^wasm-ld: error" /tmp/lk.out | head -12
echo "=== count ==="
grep -c "^wasm-ld: error" /tmp/lk.out
echo "=== files ==="
ls -la bambustudio.wasm bambustudio.js 2>&1
' 2>&1 | tail -20