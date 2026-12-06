#!/bin/bash
# emar qc APPENDS; it does not replace an existing member with the same name.
# That is why the archive kept the old png.o/pngerror.o (which still reference
# emscripten_longjmp) even after rebuilding without setjmp. Delete first.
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
rm -f $SYS/libz.a $SYS/libz-mt-legacysjlj.a
emar qc $SYS/libz.a $Z/*.o && emranlib $SYS/libz.a
ln -sf $SYS/libz.a $SYS/libz-mt-legacysjlj.a

PO=/w/sysroot-p; rm -rf $PO; mkdir -p $PO
for src in $LP/*.c; do b=$(basename "$src" .c);
  case "$b" in pngtest|pngvalid|pngfix) continue;; esac
  emcc $FLAGS -c "$src" -o "$PO/$b.o" 2>/dev/null; done
rm -f $SYS/libpng-mt-legacysjlj.a      # <-- the fix: emar qc appends
emar qc $SYS/libpng-mt-legacysjlj.a $PO/*.o && emranlib $SYS/libpng-mt-legacysjlj.a
echo "members: $(emar t $SYS/libpng-mt-legacysjlj.a | wc -l)"
echo "longjmp in archive: $(nm $SYS/libpng-mt-legacysjlj.a 2>/dev/null | grep -c emscripten_longjmp)"

echo "=== relink ==="
LINK=$(ninja -t commands bambustudio.html 2>/dev/null | tail -1)
LINK=$(printf %s "$LINK" | sed "s#/w/ow/prefix-mt/lib/opencv4/3rdparty/liblibpng.a##g")
eval "$LINK" > /tmp/lk.out 2>&1; RC=$?
if [ $RC -ne 0 ]; then echo "FAILED rc=$RC"; grep -E "^wasm-ld: error" /tmp/lk.out | head -6;
else echo "LINK OK"; ls -la bambustudio.html bambustudio.js bambustudio.wasm; fi
' 2>&1 | tail -20