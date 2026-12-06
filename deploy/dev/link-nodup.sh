#!/bin/bash
# Relink, resolving the duplicate libpng.
#
# The link line pulls libpng twice: the sysroot one (which I now build with
# atomics) and opencv4/3rdparty/liblibpng.a. wasm-ld refuses duplicate symbols,
# so drop the opencv copy - the sysroot archive is the one the rest of the tree
# is compiled against.
set -u
IMAGE=b3d-emsdk:6.0.10-55dfeab2e8aa
W=/opt/b3dwork
MOUNTS="-v /opt/b3dcache/ports:/emsdk/upstream/emscripten/cache/ports -v $W:/w -v $W/occt/prefix-7.6.0:/occt"

docker run --rm $MOUNTS -w /w/bgui "$IMAGE" bash -c '
set -u
P=/emsdk/upstream/emscripten/cache/ports
LP=$P/libpng/libpng-1.6.58
ZS=$P/zlib/zlib-1.3.2
SYS=/emsdk/upstream/emscripten/cache/sysroot/lib/wasm32-emscripten
FLAGS="-O2 -pthread -matomics -mbulk-memory"
touch build.ninja

ZOUT=/w/sysroot-mt-z; rm -rf $ZOUT; mkdir -p $ZOUT
for f in adler32 compress crc32 deflate gzclose gzlib gzread gzwrite infback inffast inflate inftrees trees uncompr zutil; do
  [ -f "$ZS/$f.c" ] && emcc $FLAGS -I$ZS -c $ZS/$f.c -o $ZOUT/$f.o 2>/dev/null
done
emar qc $SYS/libz.a $ZOUT/*.o && emranlib $SYS/libz.a

POUT=/w/sysroot-mt; rm -rf $POUT; mkdir -p $POUT
for f in png pngerror pngmem pngread pngrio pngrtran pngrutil pngset pngtrans pngwio pngwrite pngwtran pngwutil; do
  emcc $FLAGS -I$LP -I$ZS -c $LP/$f.c -o $POUT/$f.o 2>/dev/null
done
emar qc $SYS/libpng-mt-legacysjlj.a $POUT/*.o && emranlib $SYS/libpng-mt-legacysjlj.a
echo "libs ready: z=$(stat -c%s $SYS/libz.a) png=$(stat -c%s $SYS/libpng-mt-legacysjlj.a)"

echo "=== relink without the opencv libpng ==="
LINK=$(ninja -t commands bambustudio.html 2>/dev/null | tail -1)
LINK=$(printf %s "$LINK" | sed "s#/w/ow/prefix-mt/lib/opencv4/3rdparty/liblibpng.a##g")
eval "$LINK" > /tmp/lk.out 2>&1; RC=$?
if [ $RC -ne 0 ]; then
  echo "LINK FAILED rc=$RC"
  grep -E "error" /tmp/lk.out | head -12
else
  echo "LINK OK"
  ls -la bambustudio.html bambustudio.js bambustudio.wasm
fi
' 2>&1 | grep -v "^-- " | tail -25