#!/bin/bash
# Everything in ONE container run.
#
# The sysroot lives inside the image's writable layer, so artifacts produced by
# embuilder vanish when the container exits. Build the libs, alias the variant
# names the link line expects, and relink - all in the same process.
set -u
IMAGE=b3d-emsdk:6.0.10-55dfeab2e8aa
W=/opt/b3dwork
MOUNTS="-v /opt/b3dcache/ports:/emsdk/upstream/emscripten/cache/ports -v $W:/w -v $W/occt/prefix-7.6.0:/occt"

docker run --rm $MOUNTS -w /w/bgui "$IMAGE" bash -c '
set -u
SYS=/emsdk/upstream/emscripten/cache/sysroot/lib/wasm32-emscripten
touch build.ninja

echo "=== build sysroot libs ==="
embuilder build zlib  2>&1 | tail -2
embuilder build libpng 2>&1 | tail -2

echo "=== alias variant names ==="
for base in libpng libz; do
  src="$SYS/$base.a"
  if [ -f "$src" ]; then
    for suf in -mt -mt-legacysjlj -mt-debug -mt-legacysjlj-debug -legacysjlj; do
      ln -sf "$src" "$SYS/$base$suf.a"
    done
    echo "aliased $base"
  else
    echo "MISSING $src"
  fi
done

echo "=== verify ==="
ls "$SYS"/libpng*.a "$SYS"/libz*.a 2>/dev/null | head -12

echo "=== relink ==="
LINK=$(ninja -t commands bambustudio.html 2>/dev/null | tail -1)
eval "$LINK" 2>&1 | tail -20
echo "=== outputs ==="
ls -la bambustudio.html bambustudio.js bambustudio.wasm 2>&1
' 2>&1 | tail -40
