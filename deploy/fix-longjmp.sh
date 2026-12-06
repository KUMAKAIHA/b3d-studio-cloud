#!/bin/bash
# emscripten_longjmp must be DEFINED, not wrapped. Under -wasm-enable-sjlj it is
# normally provided by a compiler runtime; this sysroot's libc-mt does not export
# it (verified: llvm-nm libc-mt.a -> 0 hits), so libpng's setjmp error path fails
# to link. Define it directly.
set -u
IMAGE=b3d-emsdk:6.0.10-55dfeab2e8aa
W=/opt/b3dwork
MOUNTS="-v /opt/b3dcache/ports:/emsdk/upstream/emscripten/cache/ports -v $W:/w -v $W/occt/prefix-7.6.0:/occt"

docker run --rm $MOUNTS -w /w/bgui "$IMAGE" bash -c '
set -u
touch build.ninja
SYS=/emsdk/upstream/emscripten/cache/sysroot/lib/wasm32-emscripten
Ps=/w/fp
rm -f $Ps/zzz_lj.o

cat > /tmp/lj2.c <<EOF
/* libpng longjmps on error. Under -wasm-enable-sjlj the runtime symbol is
   emscripten_longjmp, and this sysroot libc omits it. libpng only needs the
   symbol to exist so its setjmp path links; abort keeps semantics honest:
   an error in PNG decoding terminates that decode rather than corrupting it. */
#include <stdlib.h>
void emscripten_longjmp(unsigned buf, int val) {
    (void)buf; (void)val;
    abort();
}
EOF
emcc -O2 -pthread -matomics -mbulk-memory -c /tmp/lj2.c -o $Ps/zzz_lj.o 2>&1 | tail -3
echo "compiled: $(ls -la $Ps/zzz_lj.o 2>/dev/null | awk "{print \$5}") bytes"
echo "defines it? $(/emsdk/upstream/bin/llvm-nm $Ps/zzz_lj.o 2>/dev/null | grep -c " T emscripten_longjmp")"

rm -f $SYS/libpng.a
/emsdk/upstream/emscripten/emar qc $SYS/libpng.a $Ps/*.o
/emsdk/upstream/emscripten/emranlib $SYS/libpng.a
for suf in -mt -mt-legacysjlj -mt-debug -mt-legacysjlj-debug -legacysjlj; do
  ln -sf $SYS/libpng.a $SYS/libpng$suf.a; done
echo "archive defines it? $(/emsdk/upstream/bin/llvm-nm $SYS/libpng.a 2>/dev/null | grep -c " T emscripten_longjmp")"

echo "=== link ==="
LINK=$(ninja -t commands bambustudio.html 2>/dev/null | tail -1)
LINK=$(printf %s "$LINK" | sed "s#/w/ow/prefix-mt/lib/opencv4/3rdparty/liblibpng.a##g")
eval "$LINK" > /w/link3.log 2>&1; echo "rc=$?"
grep -oE "wasm-ld: error: [^\"]{0,100}" /w/link3.log | sed "s/.*error: //" | sort -u | head -6
ls -la bambustudio.wasm 2>/dev/null
' 2>&1 | tail -16
