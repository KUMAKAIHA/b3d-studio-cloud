#!/bin/bash
# Final link attempt.
#
# The recorded link line names variant-suffixed sysroot libs (e.g.
# libpng-mt-legacysjlj.a) that a warm build cache had produced. A cold container
# only has the plain names, so alias them: the archive contents are identical,
# only the cache key differs.
set -u
IMAGE=b3d-emsdk:6.0.10-55dfeab2e8aa
W=/opt/b3dwork
MOUNTS="-v /opt/b3dcache/ports:/emsdk/upstream/emscripten/cache/ports -v $W:/w -v $W/occt/prefix-7.6.0:/occt"

docker run --rm $MOUNTS -w /w/bgui "$IMAGE" bash -c '
set -u
SYS=/emsdk/upstream/emscripten/cache/sysroot/lib/wasm32-emscripten
touch build.ninja

echo "=== alias variant libs to the plain ones ==="
for base in libpng libz; do
  src="$SYS/$base.a"
  [ -f "$src" ] || { echo "missing $src"; continue; }
  for suf in -mt -mt-legacysjlj -mt-debug -mt-legacysjlj-debug; do
    [ -f "$SYS/$base$suf.a" ] || ln -sf "$src" "$SYS/$base$suf.a"
  done
done
ls -la "$SYS" | grep -iE "png|^.*libz" | head -10

echo "=== relink ==="
LINK=$(ninja -t commands bambustudio.html 2>/dev/null | tail -1)
printf "%s" "$LINK" > /tmp/link.sh
chmod +x /tmp/link.sh
em++ --version >/dev/null 2>&1 || true
eval "$LINK" 2>&1 | tail -25
echo "=== outputs ==="
ls -la bambustudio.html bambustudio.js bambustudio.wasm 2>&1
' 2>&1 | tail -35
