#!/bin/bash
# Relink with the now-correct stub object (31 external cloud symbols verified
# with llvm-nm) and the sysroot ports pinned so em++ cannot regenerate libpng.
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

echo "=== rebuild libslic3r_gui with the patched stub ==="
/emsdk/upstream/emscripten/emar r "$LIB" "$OBJ" 2>&1 | tail -2
echo "members: $(/emsdk/upstream/emscripten/emar t "$LIB" | wc -l)"

echo "=== build atomics zlib+libpng and pin every cache key ==="
emcc -O2 -pthread -matomics -mbulk-memory -I$P/zlib/zlib-1.3.2 \
  -c $P/zlib/zlib-1.3.2/zutil.c -o /tmp/probe.o 2>/dev/null || true

ZOUT=/w/sz; rm -rf $ZOUT; mkdir -p $ZOUT
for s in $P/zlib/zlib-1.3.2/*.c; do b=$(basename "$s" .c);
  case "$b" in example|minigzip*|zlib2ansi) continue;; esac
  emcc -O2 -pthread -matomics -mbulk-memory -I$P/zlib/zlib-1.3.2 -c "$s" -o "$ZOUT/$b.o" 2>/dev/null; done
POUT=/w/sp; rm -rf $POUT; mkdir -p $POUT
for s in $P/libpng/libpng-1.6.58/*.c; do b=$(basename "$s" .c);
  case "$b" in pngtest|pngvalid|pngfix) continue;; esac
  emcc -O2 -pthread -matomics -mbulk-memory -DPNG_NO_SETJMP \
    -I$P/libpng/libpng-1.6.58 -I$P/zlib/zlib-1.3.2 -c "$s" -o "$POUT/$b.o" 2>/dev/null; done
echo "z=$(ls $ZOUT/*.o|wc -l) png=$(ls $POUT/*.o|wc -l)"

rm -f $SYS/libz.a $SYS/libpng.a
/emsdk/upstream/emscripten/emar qc $SYS/libz.a $ZOUT/*.o && /emsdk/upstream/emscripten/emranlib $SYS/libz.a
/emsdk/upstream/emscripten/emar qc $SYS/libpng.a $POUT/*.o && /emsdk/upstream/emscripten/emranlib $SYS/libpng.a
for f in libpng libz; do for suf in -mt -mt-legacysjlj -mt-debug -mt-legacysjlj-debug -legacysjlj; do
  ln -sf $SYS/$f.a $SYS/$f$suf.a; done; done
echo "keys: $(ls $SYS/libpng*.a 2>/dev/null | wc -l)"

echo "=== link ==="
LINK=$(ninja -t commands bambustudio.html 2>/dev/null | tail -1)
LINK=$(printf %s "$LINK" | sed "s#/w/ow/prefix-mt/lib/opencv4/3rdparty/liblibpng.a##g")
eval "$LINK" > /tmp/lk.out 2>&1; RC=$?
if [ $RC -ne 0 ]; then echo "FAILED rc=$RC"; grep -E "^wasm-ld: error" /tmp/lk.out | head -6
else echo "LINK OK"; ls -la bambustudio.wasm bambustudio.js bambustudio.html
  echo "=== cloud symbols in the wasm? ==="
  strings bambustudio.wasm | grep -c "b3d_cloud" || echo 0
fi
' 2>&1 | tail -25
