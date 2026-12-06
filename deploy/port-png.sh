#!/bin/bash
# The right libpng is the one emscripten itself builds as a port - it has every
# API and the correct feature set. Ask the port system for the pthread variant
# by building with the flags that select that cache key.
set -u
IMAGE=b3d-emsdk:6.0.10-55dfeab2e8aa
W=/opt/b3dwork
MOUNTS="-v /opt/b3dcache/ports:/emsdk/upstream/emscripten/cache/ports -v $W:/w -v $W/occt/prefix-7.6.0:/occt"

docker run --rm $MOUNTS -w /tmp "$IMAGE" bash -c '
set -u
SYS=/emsdk/upstream/emscripten/cache/sysroot/lib/wasm32-emscripten
cat > t.c <<EOF
#include <png.h>
int main(void){ return (int)(size_t)png_create_read_struct(PNG_LIBPNG_VER_STRING,0,0,0); }
EOF
echo "=== ask emcc for the -mt port by linking with -pthread ==="
emcc t.c -o t.js -pthread -sALLOW_MEMORY_GROWTH 2>&1 | tail -5
echo "=== variants now ==="
ls "$SYS" | grep -iE "png|libz" | head -20
echo "=== symbol count in each png archive ==="
for f in "$SYS"/libpng*.a; do
  [ -f "$f" ] || continue
  echo "$(basename $f): $(emar t "$f" 2>/dev/null | wc -l) members"
done
' 2>&1 | grep -v "^-- " | tail -25