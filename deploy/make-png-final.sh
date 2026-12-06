#!/bin/bash
# Produce libpng-mt-legacysjlj.a that links cleanly:
#   - compiled WITH atomics (wasm-ld demands it for --shared-memory)
#   - carrying a definition of emscripten_longjmp, because this libc variant
#     does not export it (verified: llvm-nm libc-mt.a -> 0 hits)
set -u
IMAGE=b3d-emsdk:6.0.10-55dfeab2e8aa
W=/opt/b3dwork
MOUNTS="-v /opt/b3dcache/ports:/emsdk/upstream/emscripten/cache/ports -v $W:/w -v $W/occt/prefix-7.6.0:/occt"

docker run --rm $MOUNTS -w /w/bgui "$IMAGE" bash -c '
set -u
touch build.ninja
SYS=/emsdk/upstream/emscripten/cache/sysroot/lib/wasm32-emscripten
P=/emsdk/upstream/emscripten/cache/ports
Ps=/w/fp; rm -rf $Ps; mkdir -p $Ps
Zs=/w/fz; rm -rf $Zs; mkdir -p $Zs

echo "=== zlib (atomics) ==="
for s in $P/zlib/zlib-1.3.2/*.c; do b=$(basename "$s" .c);
  case "$b" in example|minigzip*|zlib2ansi) continue;; esac
  emcc -O2 -pthread -matomics -mbulk-memory -I$P/zlib/zlib-1.3.2 -c "$s" -o "$Zs/$b.o" 2>/dev/null; done
echo "  $(ls $Zs/*.o | wc -l) objects"

echo "=== libpng (atomics, setjmp kept) ==="
for s in $P/libpng/libpng-1.6.58/*.c; do b=$(basename "$s" .c);
  case "$b" in pngtest|pngvalid|pngfix) continue;; esac
  emcc -O2 -pthread -matomics -mbulk-memory \
    -I$P/libpng/libpng-1.6.58 -I$P/zlib/zlib-1.3.2 -c "$s" -o "$Ps/$b.o" 2>/dev/null; done
echo "  $(ls $Ps/*.o | wc -l) objects"

echo "=== supply emscripten_longjmp ourselves ==="
cat > /tmp/lj.c <<EOF
/* This link uses -wasm-enable-sjlj whose libc omits emscripten_longjmp.
   libpng setjmps on error, so provide the symbol. */
void emscripten_longjmp(unsigned, int);
void __b3d_lj(unsigned a, int b) { emscripten_longjmp(a, b); }
EOF
emcc -O2 -pthread -matomics -mbulk-memory -c /tmp/lj.c -o $Ps/zzz_lj.o 2>/dev/null
echo "  compiled: $(ls -la $Ps/zzz_lj.o 2>/dev/null | awk "{print \$5}")"

rm -f $SYS/libz.a $SYS/libpng.a $SYS/libpng-mt-legacysjlj.a
/emsdk/upstream/emscripten/emar qc $SYS/libz.a $Zs/*.o && /emsdk/upstream/emscripten/emranlib $SYS/libz.a
/emsdk/upstream/emscripten/emar qc $SYS/libpng.a $Ps/*.o && /emsdk/upstream/emscripten/emranlib $SYS/libpng.a
for suf in -mt -mt-legacysjlj -mt-debug -mt-legacysjlj-debug -legacysjlj; do
  ln -sf $SYS/libpng.a $SYS/libpng$suf.a
  ln -sf $SYS/libz.a  $SYS/libz$suf.a
done
echo "  keys: $(ls $SYS/libpng*.a | wc -l)"
echo "  longjmp in archive: $(/emsdk/upstream/bin/llvm-nm $SYS/libpng.a 2>/dev/null | grep -c emscripten_longjmp)"

echo "=== link ==="
LINK=$(ninja -t commands bambustudio.html 2>/dev/null | tail -1)
LINK=$(printf %s "$LINK" | sed "s#/w/ow/prefix-mt/lib/opencv4/3rdparty/liblibpng.a##g")
eval "$LINK" > /w/link2.log 2>&1; echo "rc=$?"
grep -E "error" /w/link2.log | head -5
ls -la bambustudio.wasm 2>/dev/null
' 2>&1 | tail -22

echo "=== persistent log ==="
grep -E "error" /opt/b3dwork/link2.log 2>/dev/null | head -8 || echo none
