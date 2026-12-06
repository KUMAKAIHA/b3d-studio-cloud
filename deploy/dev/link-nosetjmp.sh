#!/bin/bash
# Remove the emscripten_longjmp dependency entirely.
#
# libpng longjmps on error (pngerror.c setjmp path). This link uses
# -mllvm -wasm-enable-sjlj, whose libc does not export emscripten_longjmp, so
# every archive that references it fails to link. PNG_NO_SETJMP compiles the
# error path without setjmp at all - libpng then just returns on error, which
# is fine for our use (we only decode PNGs the app wrote itself).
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
FLAGS="-O2 -pthread -matomics -mbulk-memory -DPNG_NO_SETJMP -I$LP -I$ZS"

Z=/w/sysroot-z; rm -rf $Z; mkdir -p $Z
for src in $ZS/*.c; do b=$(basename "$src" .c);
  case "$b" in example|minigzip|minigzip64) continue;; esac
  emcc $FLAGS -c "$src" -o "$Z/$b.o" 2>/dev/null; done
emar qc $SYS/libz.a $Z/*.o && emranlib $SYS/libz.a

PO=/w/sysroot-p; rm -rf $PO; mkdir -p $PO
for src in $LP/*.c; do b=$(basename "$src" .c);
  case "$b" in pngtest|pngvalid|pngfix) continue;; esac
  emcc $FLAGS -c "$src" -o "$PO/$b.o" 2>/dev/null; done
emar qc $SYS/libpng-mt-legacysjlj.a $PO/*.o && emranlib $SYS/libpng-mt-legacysjlj.a
echo "png=$(stat -c%s $SYS/libpng-mt-legacysjlj.a) z=$(stat -c%s $SYS/libz.a)"
echo "longjmp refs: $(nm $PO/*.o 2>/dev/null | grep -c emscripten_longjmp)"

echo "=== relink ==="
LINK=$(ninja -t commands bambustudio.html 2>/dev/null | tail -1)
LINK=$(printf %s "$LINK" | sed "s#/w/ow/prefix-mt/lib/opencv4/3rdparty/liblibpng.a##g")
eval "$LINK" > /tmp/lk.out 2>&1; RC=$?
if [ $RC -ne 0 ]; then echo "FAILED rc=$RC"; grep -E "^wasm-ld: error" /tmp/lk.out | head -6;
else echo "LINK OK"; ls -la bambustudio.html bambustudio.js bambustudio.wasm; fi
' 2>&1 | tail -20