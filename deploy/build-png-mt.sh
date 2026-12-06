#!/bin/bash
# Build libpng WITH pthreads/atomics, then relink - one container run.
#
# The plain embuilder build produces png.c.o without the atomics feature and
# wasm-ld rejects it for a --shared-memory link:
#   "--shared-memory is disallowed by png.c.o because it was not compiled with
#    atomics or bulk-memory features"
# Aliasing the archive to the -mt name does not change the object inside it.
set -u
IMAGE=b3d-emsdk:6.0.10-55dfeab2e8aa
W=/opt/b3dwork
MOUNTS="-v /opt/b3dcache/ports:/emsdk/upstream/emscripten/cache/ports -v $W:/w -v $W/occt/prefix-7.6.0:/occt"

docker run --rm $MOUNTS -w /w/bgui "$IMAGE" bash -c '
set -u
SYS=/emsdk/upstream/emscripten/cache/sysroot/lib/wasm32-emscripten
touch build.ninja
echo "=== build zlib with pthread ==="
embuilder build zlib 2>&1 | tail -3
echo "=== build libpng with pthread ==="
embuilder build libpng 2>&1 | tail -3
echo "=== variants ==="
ls "$SYS" | grep -iE "png|libz" | head -20
echo "=== do any objects have atomics? ==="
cd /tmp && rm -rf chk && mkdir chk && cd chk
for f in "$SYS"/libpng*.a; do
  [ -f "$f" ] || continue
  n=$(basename "$f")
  emar x "$f" png.c.o 2>/dev/null || continue
  feats=$(wasm-objdump -h png.c.o 2>/dev/null | grep -ci atomic || true)
  echo "$n atomics_sections=$feats"
  rm -f png.c.o
done
' 2>&1 | grep -v "^-- " | tail -30