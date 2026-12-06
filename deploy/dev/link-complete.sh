#!/bin/bash
# Build zlib + libpng (atomics) and define emscripten_longjmp, then link, all in
# one container run. Both archives must exist before em++ runs: it checks them
# eagerly and dies on whichever is missing.
set -u
IMAGE=b3d-emsdk:6.0.10-55dfeab2e8aa
W=/opt/b3dwork
MOUNTS="-v /opt/b3dcache/ports:/emsdk/upstream/emscripten/cache/ports -v $W:/w -v $W/occt/prefix-7.6.0:/occt"

docker run --rm $MOUNTS -w /w/bgui "$IMAGE" bash -c '
set -u
touch build.ninja
SYS=/emsdk/upstream/emscripten/cache/sysroot/lib/wasm32-emscripten
P=/emsdk/upstream/emscripten/cache/ports
Zs=/w/cz; Ps=/w/cp; rm -rf $Zs $Ps; mkdir -p $Zs $Ps

echo "=== zlib ==="
for s in $P/zlib/zlib-1.3.2/*.c; do b=$(basename "$s" .c);
  case "$b" in example|minigzip*|zlib2ansi) continue;; esac
  emcc -O2 -pthread -matomics -mbulk-memory -I$P/zlib/zlib-1.3.2 -c "$s" -o "$Zs/$b.o" 2>/dev/null; done
echo "=== libpng ==="
for s in $P/libpng/libpng-1.6.58/*.c; do b=$(basename "$s" .c);
  case "$b" in pngtest|pngvalid|pngfix) continue;; esac
  emcc -O2 -pthread -matomics -mbulk-memory -I$P/libpng/libpng-1.6.58 -I$P/zlib/zlib-1.3.2 -c "$s" -o "$Ps/$b.o" 2>/dev/null; done
echo "=== emscripten_longjmp ==="
printf "#include <stdlib.h>\nvoid emscripten_longjmp(unsigned b,int v){(void)b;(void)v;abort();}\n" > /tmp/lj.c
emcc -O2 -pthread -matomics -mbulk-memory -c /tmp/lj.c -o $Ps/zzz_lj.o 2>/dev/null

rm -f $SYS/libz.a $SYS/libpng.a
/emsdk/upstream/emscripten/emar qc $SYS/libz.a $Zs/*.o && /emsdk/upstream/emscripten/emranlib $SYS/libz.a
/emsdk/upstream/emscripten/emar qc $SYS/libpng.a $Ps/*.o && /emsdk/upstream/emscripten/emranlib $SYS/libpng.a
for f in libpng libz; do for suf in -mt -mt-legacysjlj -mt-debug -mt-legacysjlj-debug -legacysjlj; do
  ln -sf $SYS/$f.a $SYS/$f$suf.a; done; done
echo "  z=$(stat -c%s $SYS/libz.a) png=$(stat -c%s $SYS/libpng.a) keys=$(ls $SYS/libpng*.a | wc -l)"

echo "=== link ==="
LINK=$(ninja -t commands bambustudio.html 2>/dev/null | tail -1)
LINK=$(printf %s "$LINK" | sed "s#/w/ow/prefix-mt/lib/opencv4/3rdparty/liblibpng.a##g")
# emcc validates that invoke_ exports imply longjmp support; the link already
# passes -mllvm -wasm-enable-sjlj, but emcc's own flag is separate.
LINK=$(printf %s "$LINK" | sed "s#-pthread#-pthread -sSUPPORT_LONGJMP=wasm#")
eval "$LINK" > /w/link4.log 2>&1; echo "rc=$?"
echo "--- errors ---"
grep -oE "error: [^\"]{0,110}" /w/link4.log | sed "s/error: //" | sort -u | head -6
echo "--- result ---"
ls -la bambustudio.wasm 2>/dev/null
echo "cloud syms: $(strings bambustudio.wasm 2>/dev/null | grep -c b3d_cloud)"
' 2>&1 | tail -20
