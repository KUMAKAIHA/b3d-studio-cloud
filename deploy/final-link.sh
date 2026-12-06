#!/bin/bash
# Build the atomics libpng and relink bambustudio.html - ONE container run
# (the sysroot is in the container writable layer; it must not be split).
set -u
IMAGE=b3d-emsdk:6.0.10-55dfeab2e8aa
W=/opt/b3dwork
MOUNTS="-v /opt/b3dcache/ports:/emsdk/upstream/emscripten/cache/ports -v $W:/w -v $W/occt/prefix-7.6.0:/occt"

docker run --rm $MOUNTS -w /w/bgui "$IMAGE" bash -c '
set -u
P=/emsdk/upstream/emscripten/cache/ports
LP=$P/libpng/libpng-1.6.58
ZL=$P/zlib/zlib-1.3.2
SYS=/emsdk/upstream/emscripten/cache/sysroot/lib/wasm32-emscripten
touch build.ninja

echo "=== build atomics libpng ==="
OUT=/w/sysroot-mt; rm -rf $OUT; mkdir -p $OUT
FLAGS="-O2 -pthread -matomics -mbulk-memory -I$LP -I$ZL"
for f in png pngerror pngmem pngread pngrio pngrtran pngrutil pngset pngtrans pngwio pngwrite pngwtran pngwutil; do
  emcc $FLAGS -c $LP/$f.c -o $OUT/$f.o 2>/dev/null
done
emar qc $SYS/libpng-mt-legacysjlj.a $OUT/*.o
emranlib $SYS/libpng-mt-legacysjlj.a
echo "libpng-mt: $(stat -c%s $SYS/libpng-mt-legacysjlj.a) bytes"

echo "=== relink ==="
LINK=$(ninja -t commands bambustudio.html 2>/dev/null | tail -1)
eval "$LINK" > /tmp/lk.out 2>&1
RC=$?
if [ $RC -ne 0 ]; then
  echo "LINK FAILED rc=$RC"
  grep -E "error" /tmp/lk.out | head -12
else
  echo "LINK OK"
  ls -la bambustudio.html bambustudio.js bambustudio.wasm
  echo "=== cloud symbols exported? ==="
  grep -c "b3d_lan_incoming" bambustudio.js || true
fi
' 2>&1 | grep -v "^-- " | tail -30