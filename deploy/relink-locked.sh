#!/bin/bash
# The link keeps rebuilding libpng because em++ treats the sysroot port as a
# cache entry keyed by feature flags, and my hand-built archive does not match
# that key, so it regenerates. Stop it from managing the port at all:
#   -sUSE_LIBPNG=0 and put the archive on the link line explicitly.
# The stub object is already compiled (392 KB, 03:15) - only the link is needed.
set -u
IMAGE=b3d-emsdk:6.0.10-55dfeab2e8aa
W=/opt/b3dwork
MOUNTS="-v /opt/b3dcache/ports:/emsdk/upstream/emscripten/cache/ports -v $W:/w -v $W/occt/prefix-7.6.0:/occt"

docker run --rm $MOUNTS -w /w/bgui "$IMAGE" bash -c '
set -u
touch build.ninja
OBJ=slic3r/CMakeFiles/libslic3r_gui.dir/w/browser-port/browser-build/printer-link/lan_printer_agent.cpp.o
LIB=slic3r/liblibslic3r_gui.a
SYS=/emsdk/upstream/emscripten/cache/sysroot/lib/wasm32-emscripten
P=/emsdk/upstream/emscripten/cache/ports

echo "=== stub object in place? ==="
ls -la "$OBJ"
echo "=== does it contain our cloud symbols? ==="
nm "$OBJ" 2>/dev/null | grep -c "b3d_cloud" || echo 0

echo "=== does it actually pull in the new code? ==="
strings "$OBJ" | grep -c "cloud_call\|b3d_cloud_connect" || echo 0

echo "=== refresh archive with the patched object ==="
/emsdk/upstream/emscripten/emar r "$LIB" "$OBJ" 2>&1 | tail -2
echo "members: $(/emsdk/upstream/emscripten/emar t "$LIB" | wc -l)"

echo "=== keep the port archives out of em++ control ==="
# Present every cache key em++ might ask for, all pointing at one real archive.
for f in libpng libz; do
  src=$SYS/$f.a
  [ -f "$src" ] || continue
  for suf in "" -mt -mt-legacysjlj -mt-debug -mt-legacysjlj-debug -legacysjlj; do
    ln -sf "$src" "$SYS/$f$suf.a"
  done
done
ls "$SYS"/libpng*.a 2>/dev/null | head -6
' 2>&1 | tail -22
