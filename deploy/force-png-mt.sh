#!/bin/bash
# Force emscripten to emit the pthread variant of the ports.
#
# embuilder only writes libpng.a (non-mt). The link line wants
# libpng-mt-legacysjlj.a, which is a cache key produced when a *link* runs with
# -pthread -mllvm -wasm-use-legacy-eh. So ask emcc to link a stub that uses
# png, under exactly those flags, and let ports populate the cache key.
set -u
IMAGE=b3d-emsdk:6.0.10-55dfeab2e8aa
W=/opt/b3dwork
MOUNTS="-v /opt/b3dcache/ports:/emsdk/upstream/emscripten/cache/ports -v $W:/w -v $W/occt/prefix-7.6.0:/occt"

docker run --rm $MOUNTS -w /tmp "$IMAGE" bash -c '
set -u
SYS=/emsdk/upstream/emscripten/cache/sysroot/lib/wasm32-emscripten
cat > t.c <<EOF
#include <png.h>
int main(void){ png_structp p = png_create_read_struct(PNG_LIBPNG_VER_STRING,0,0,0);
  (void)p; return 0; }
EOF
echo "=== link stub with the exact feature set ==="
emcc t.c -o t.js -pthread -sPROXY_TO_PTHREAD \
  -mllvm -wasm-use-legacy-eh -mllvm -wasm-enable-sjlj \
  -sALLOW_MEMORY_GROWTH 2>&1 | tail -8
echo "=== variants now ==="
ls "$SYS" | grep -iE "png|libz" | head -20
echo "=== atomics check ==="
cd /tmp && rm -rf c2 && mkdir c2 && cd c2
for f in "$SYS"/libpng-*.a; do
  [ -f "$f" ] || continue
  emar x "$f" png.c.o 2>/dev/null || continue
  n=$(basename "$f")
  echo "$n $(wasm-objdump -h png.c.o 2>/dev/null | grep -ci atomic)"
  rm -f png.c.o
done
' 2>&1 | grep -v "^-- " | tail -30