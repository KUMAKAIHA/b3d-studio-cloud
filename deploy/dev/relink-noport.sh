#!/bin/bash
# em++ regenerates the sysroot port archive during the link, overwriting whatever
# I pin. Two ways around it:
#   1. put the link line's libpng reference first, ahead of the sysroot search
#   2. drop -sUSE_LIBPNG and supply the archive by absolute path
# Try (1) first: it needs no flag surgery.
set -u
IMAGE=b3d-emsdk:6.0.10-55dfeab2e8aa
W=/opt/b3dwork
MOUNTS="-v /opt/b3dcache/ports:/emsdk/upstream/emscripten/cache/ports -v $W:/w -v $W/occt/prefix-7.6.0:/occt"

docker run --rm $MOUNTS -w /w/bgui "$IMAGE" bash -c '
set -u
touch build.ninja
SYS=/emsdk/upstream/emscripten/cache/sysroot/lib/wasm32-emscripten
P=/emsdk/upstream/emscripten/cache/ports
OUT=/w/mylibs; mkdir -p $OUT

echo "=== build libpng+libz that satisfy BOTH atomics and longjmp ==="
Zs=/w/mz; Ps=/w/mp; rm -rf $Zs $Ps; mkdir -p $Zs $Ps
for s in $P/zlib/zlib-1.3.2/*.c; do b=$(basename "$s" .c);
  case "$b" in example|minigzip*|zlib2ansi) continue;; esac
  emcc -O2 -pthread -matomics -mbulk-memory -I$P/zlib/zlib-1.3.2 -c "$s" -o "$Zs/$b.o" 2>/dev/null; done
for s in $P/libpng/libpng-1.6.58/*.c; do b=$(basename "$s" .c);
  case "$b" in pngtest|pngvalid|pngfix) continue;; esac
  emcc -O2 -pthread -matomics -mbulk-memory \
    -I$P/libpng/libpng-1.6.58 -I$P/zlib/zlib-1.3.2 -c "$s" -o "$Ps/$b.o" 2>/dev/null; done

# setjmp path needs emscripten_longjmp; ask the toolchain which object defines it
LJ=$(/emsdk/upstream/bin/llvm-nm /emsdk/upstream/emscripten/cache/sysroot/lib/wasm32-emscripten/libc-mt.a 2>/dev/null | grep -c " T emscripten_longjmp" || echo 0)
echo "libc-mt defines emscripten_longjmp: $LJ"

rm -f $OUT/libz.a $OUT/libpng.a
/emsdk/upstream/emscripten/emar qc $OUT/libz.a $Zs/*.o && /emsdk/upstream/emscripten/emranlib $OUT/libz.a
/emsdk/upstream/emscripten/emar qc $OUT/libpng.a $Ps/*.o && /emsdk/upstream/emscripten/emranlib $OUT/libpng.a
echo "ours: z=$(ls $Zs/*.o|wc -l) png=$(ls $Ps/*.o|wc -l)"

echo "=== link, forcing OUR archives first on the line ==="
LINK=$(ninja -t commands bambustudio.html 2>/dev/null | tail -1)
LINK=$(printf %s "$LINK" | sed "s#/w/ow/prefix-mt/lib/opencv4/3rdparty/liblibpng.a##g")
# prepend our archives right after the object list start
LINK=$(printf %s "$LINK" | sed "s#-o bambustudio.wasm#-o bambustudio.wasm $OUT/libpng.a $OUT/libz.a#")
eval "$LINK" > /tmp/lk.out 2>&1; RC=$?
if [ $RC -ne 0 ]; then echo "FAILED rc=$RC"; grep -E "^wasm-ld: error" /tmp/lk.out | head -6
else echo "LINK OK"; ls -la bambustudio.wasm; strings bambustudio.wasm | grep -c b3d_cloud; fi
' 2>&1 | tail -20
