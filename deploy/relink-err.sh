#!/bin/bash
# Capture the ACTUAL linker error. tail was cutting off the head of the message,
# which is where em++ puts the real reason.
set -u
IMAGE=b3d-emsdk:6.0.10-55dfeab2e8aa
W=/opt/b3dwork
MOUNTS="-v /opt/b3dcache/ports:/emsdk/upstream/emscripten/cache/ports -v $W:/w -v $W/occt/prefix-7.6.0:/occt"

docker run --rm $MOUNTS -w /w/bgui "$IMAGE" bash -c '
set -u
SYS=/emsdk/upstream/emscripten/cache/sysroot/lib/wasm32-emscripten
touch build.ninja
embuilder build zlib >/dev/null 2>&1
embuilder build libpng >/dev/null 2>&1
for base in libpng libz; do
  src="$SYS/$base.a"
  [ -f "$src" ] && for suf in -mt -mt-legacysjlj -mt-debug -mt-legacysjlj-debug -legacysjlj; do ln -sf "$src" "$SYS/$base$suf.a"; done
done
echo "=== libs present ==="
ls "$SYS" | grep -icE "png|libz"
LINK=$(ninja -t commands bambustudio.html 2>/dev/null | tail -1)
eval "$LINK" > /tmp/link.out 2>&1
echo "=== FIRST 40 LINES OF ERROR ==="
head -40 /tmp/link.out
echo "=== error/warning keywords ==="
grep -oE "wasm-ld: error:[^\n]{0,150}" /tmp/link.out | head -10
grep -oE "error: [^\n]{0,150}" /tmp/link.out | head -10
' 2>&1 | grep -v '^-- ' | head -60
