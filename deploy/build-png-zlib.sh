#!/bin/bash
# Compile libpng with -pthread -matomics and link it into a replacement
# libpng-mt-legacysjlj.a. zlib headers come from the extracted port.
set -u
IMAGE=b3d-emsdk:6.0.10-55dfeab2e8aa
W=/opt/b3dwork
MOUNTS="-v /opt/b3dcache/ports:/emsdk/upstream/emscripten/cache/ports -v $W:/w -v $W/occt/prefix-7.6.0:/occt"

docker run --rm $MOUNTS -w /tmp "$IMAGE" bash -c '
set -u
P=/emsdk/upstream/emscripten/cache/ports
LP=$P/libpng/libpng-1.6.58
ZL=$(find $P/zlib -maxdepth 2 -name zlib.h 2>/dev/null | head -1)
ZL=$(dirname "$ZL")
echo "zlib headers: $ZL"
[ -f "$ZL/zlib.h" ] || { echo "FAIL: no zlib.h"; exit 1; }
OUT=/w/sysroot-mt
mkdir -p $OUT
FLAGS="-O2 -pthread -matomics -mbulk-memory -I$LP -I$ZL"
ok=0
for f in png pngerror pngmem pngread pngrio pngrtran pngrutil pngset pngtrans pngwio pngwrite pngwtran pngwutil; do
  emcc $FLAGS -c $LP/$f.c -o $OUT/$f.o 2>/dev/null && ok=$((ok+1)) || echo "skip $f"
done
echo "compiled $ok objects"
ls $OUT/*.o 2>/dev/null | head -5
echo "=== atomics check ==="
for o in $OUT/*.o; do echo "$(basename $o) $(wasm-objdump -h $o 2>/dev/null | grep -ci atomic)"; done | head -6
echo "=== archive it ==="
SYS=/emsdk/upstream/emscripten/cache/sysroot/lib/wasm32-emscripten
emar qc $SYS/libpng-mt-legacysjlj.a $OUT/*.o 2>&1 | tail -3
emranlib $SYS/libpng-mt-legacysjlj.a 2>&1 | tail -2
ls -la $SYS/libpng-mt-legacysjlj.a 2>&1
' 2>&1 | grep -v "^-- " | tail -30