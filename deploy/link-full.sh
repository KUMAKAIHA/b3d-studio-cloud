#!/bin/bash
# Build libpng from ALL its sources with -pthread -matomics, then relink.
#
# Every previous attempt failed for a different, now-understood reason:
#   - embuilder libpng      -> complete APIs but compiled WITHOUT atomics,
#                              wasm-ld rejects it for --shared-memory link
#   - my 13-file compile    -> atomics OK but missing pngget.c etc, so
#                              png_get_image_width was undefined
# So: all sources, with atomics. That is the intersection of the two needs.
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
touch build.ninja
FLAGS="-O2 -pthread -matomics -mbulk-memory -I$LP -I$ZS"

echo "=== zlib: every source, atomics ==="
Z=/w/sysroot-z; rm -rf $Z; mkdir -p $Z
n=0
for src in $ZS/*.c; do
  b=$(basename "$src" .c)
  case "$b" in example|minigzip|minigzip64) continue;; esac
  emcc $FLAGS -c "$src" -o "$Z/$b.o" 2>/dev/null && n=$((n+1))
done
echo "zlib objects: $n"
emar qc $SYS/libz.a $Z/*.o && emranlib $SYS/libz.a

echo "=== libpng: every source, atomics ==="
PO=/w/sysroot-p; rm -rf $PO; mkdir -p $PO
n=0
for src in $LP/*.c; do
  b=$(basename "$src" .c)
  case "$b" in pngtest|pngvalid|pngfix|libpng-config) continue;; esac
  emcc $FLAGS -c "$src" -o "$PO/$b.o" 2>/dev/null && n=$((n+1))
done
echo "libpng objects: $n"
emar qc $SYS/libpng-mt-legacysjlj.a $PO/*.o && emranlib $SYS/libpng-mt-legacysjlj.a
echo "sizes: png=$(stat -c%s $SYS/libpng-mt-legacysjlj.a) z=$(stat -c%s $SYS/libz.a)"

echo "=== relink ==="
LINK=$(ninja -t commands bambustudio.html 2>/dev/null | tail -1)
LINK=$(printf %s "$LINK" | sed "s#/w/ow/prefix-mt/lib/opencv4/3rdparty/liblibpng.a##g")
eval "$LINK" > /tmp/lk.out 2>&1; RC=$?
if [ $RC -ne 0 ]; then
  echo "FAILED rc=$RC"; grep -E "^wasm-ld: error" /tmp/lk.out | head -8
else
  echo "LINK OK"
  ls -la bambustudio.html bambustudio.js bambustudio.wasm
fi
' 2>&1 | tail -25