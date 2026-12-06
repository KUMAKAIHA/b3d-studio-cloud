#!/bin/bash
# Compile libpng from source with the exact feature set the relink needs,
# instead of fighting embuilder cache keys.
#
# Confirmed constraints, each from a failing run:
#   - wasm-ld rejects non-atomics objects for --shared-memory
#   - -pthread with -wasm-use-legacy-eh is rejected by clang
#   - so build with -pthread alone; the legacy-eh flags only matter for C++
#     exception handling, not for libpng.
set -u
IMAGE=b3d-emsdk:6.0.10-55dfeab2e8aa
W=/opt/b3dwork
MOUNTS="-v /opt/b3dcache/ports:/emsdk/upstream/emscripten/cache/ports -v $W:/w -v $W/occt/prefix-7.6.0:/occt"

docker run --rm $MOUNTS -w /tmp "$IMAGE" bash -c '
set -u
SRC=/emsdk/upstream/emscripten/cache/ports/libpng/libpng-1.6.58
OUT=/w/sysroot-mt
mkdir -p $OUT
ls $SRC/png.c >/dev/null || { echo "no libpng source"; exit 1; }
echo "=== compiling libpng with -pthread -matomics ==="
emcc -O2 -pthread -matomics -mbulk-memory \
  -I$SRC -I/emsdk/upstream/emscripten/cache/ports/zlib \
  -c $SRC/png.c -o $OUT/png.o 2>&1 | tail -6
emcc -O2 -pthread -matomics -mbulk-memory \
  -I$SRC -I/emsdk/upstream/emscripten/cache/ports/zlib \
  -c $SRC/pngerror.c -o $OUT/pngerror.o 2>&1 | tail -4
emcc -O2 -pthread -matomics -mbulk-memory \
  -I$SRC -c $SRC/pngmem.c -o $OUT/pngmem.o 2>&1 | tail -4
emcc -O2 -pthread -matomics -mbulk-memory \
  -I$SRC -c $SRC/pngread.c -o $OUT/pngread.o 2>&1 | tail -4
echo "=== objects ==="
ls -la $OUT/*.o 2>&1 | head
echo "=== atomics present? ==="
for o in $OUT/*.o; do echo "$o $(wasm-objdump -h $o 2>/dev/null | grep -ci atomic)"; done
' 2>&1 | grep -v "^-- " | tail -30