#!/bin/bash
# Final: embuilder gives the complete libpng/libz (all APIs, 915 KB / 296 KB).
# The link line names the -mt-legacysjlj variant, so expose the real archives
# under those names and relink - same container run.
set -u
IMAGE=b3d-emsdk:6.0.10-55dfeab2e8aa
W=/opt/b3dwork
MOUNTS="-v /opt/b3dcache/ports:/emsdk/upstream/emscripten/cache/ports -v $W:/w -v $W/occt/prefix-7.6.0:/occt"

docker run --rm $MOUNTS -w /w/bgui "$IMAGE" bash -c '
set -u
SYS=/emsdk/upstream/emscripten/cache/sysroot/lib/wasm32-emscripten
touch build.ninja
embuilder build zlib libpng >/dev/null 2>&1
echo "libs: png=$(stat -c%s $SYS/libpng.a) z=$(stat -c%s $SYS/libz.a)"

echo "=== expose variant names ==="
for base in libpng libz; do
  for suf in -mt -mt-legacysjlj -mt-debug -mt-legacysjlj-debug; do
    ln -sf "$SYS/$base.a" "$SYS/$base$suf.a"
  done
done
ls -la $SYS/libpng-mt-legacysjlj.a $SYS/libz.a

echo "=== relink ==="
LINK=$(ninja -t commands bambustudio.html 2>/dev/null | tail -1)
LINK=$(printf %s "$LINK" | sed "s#/w/ow/prefix-mt/lib/opencv4/3rdparty/liblibpng.a##g")
eval "$LINK" > /tmp/lk.out 2>&1; RC=$?
if [ $RC -ne 0 ]; then
  echo "FAILED rc=$RC"; grep -E "error" /tmp/lk.out | head -10
else
  echo "LINK OK"
  ls -la bambustudio.html bambustudio.js bambustudio.wasm
  echo "=== cloud symbol reachable from JS? ==="
  grep -o "b3d_lan_incoming" bambustudio.js | head -1
fi
' 2>&1 | grep -v "^-- " | tail -25