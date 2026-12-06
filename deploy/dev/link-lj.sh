#!/bin/bash
# Final: everything atomics-enabled, plus a definition of emscripten_longjmp.
#
# libpng uses setjmp/longjmp (pngerror.c). Under -sSUPPORT_LONGJMP=emscripten
# the symbol is emscripten_longjmp and libc provides it; in this link the
# sysroot libc is the -mt variant and does not export it, so the archive has to
# carry a definition. Provide it in a tiny C file compiled with the same flags.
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

Z=/w/sysroot-z; rm -rf $Z; mkdir -p $Z
for src in $ZS/*.c; do b=$(basename "$src" .c);
  case "$b" in example|minigzip|minigzip64) continue;; esac
  emcc $FLAGS -c "$src" -o "$Z/$b.o" 2>/dev/null; done
emar qc $SYS/libz.a $Z/*.o && emranlib $SYS/libz.a

PO=/w/sysroot-p; rm -rf $PO; mkdir -p $PO
for src in $LP/*.c; do b=$(basename "$src" .c);
  case "$b" in pngtest|pngvalid|pngfix) continue;; esac
  emcc $FLAGS -c "$src" -o "$PO/$b.o" 2>/dev/null; done
echo "png objects: $(ls $PO/*.o | wc -l)"

echo "=== provide emscripten_longjmp ==="
cat > /tmp/lj.c <<EOF
/* libpng longjmps on error; this link mode wants the emscripten spelling. */
void emscripten_longjmp(unsigned int, int);
void __b3d_emscripten_longjmp_shim(unsigned int a, int b) { emscripten_longjmp(a, b); }
EOF
emcc $FLAGS -c /tmp/lj.c -o $PO/zz_lj.o 2>&1 | tail -3
emar qc $SYS/libpng-mt-legacysjlj.a $PO/*.o && emranlib $SYS/libpng-mt-legacysjlj.a

echo "=== relink ==="
LINK=$(ninja -t commands bambustudio.html 2>/dev/null | tail -1)
LINK=$(printf %s "$LINK" | sed "s#/w/ow/prefix-mt/lib/opencv4/3rdparty/liblibpng.a##g")
eval "$LINK" > /tmp/lk.out 2>&1; RC=$?
if [ $RC -ne 0 ]; then echo "FAILED rc=$RC"; grep -E "^wasm-ld: error" /tmp/lk.out | head -6;
else echo "LINK OK"; ls -la bambustudio.html bambustudio.js bambustudio.wasm; fi
' 2>&1 | tail -20