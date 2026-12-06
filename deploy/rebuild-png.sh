#!/bin/bash
# Produce libpng-mt-legacysjlj.a (and its siblings) in the sysroot.
# embuilder has no --pthread flag: variants are selected by the environment the
# toolchain is invoked with. The link line wants the "-mt-legacysjlj" build,
# which is what emcc emits for -pthread without wasm exceptions.
set -u
IMAGE=b3d-emsdk:6.0.10-55dfeab2e8aa
W=/opt/b3dwork
MOUNTS="-v /opt/b3dcache/ports:/emsdk/upstream/emscripten/cache/ports -v $W:/w -v $W/occt/prefix-7.6.0:/occt"

docker run --rm $MOUNTS "$IMAGE" bash -c '
echo "=== plain libpng ==="
embuilder build libpng 2>&1 | tail -3

echo "=== pthread libpng ==="
EMCC_CFLAGS="-pthread" embuilder build libpng 2>&1 | tail -3

echo "=== try embuilder rebuild with -pthread via env ==="
EMCC_CFLAGS="-pthread -sWASM_BIGINT" embuilder rebuild libpng 2>&1 | tail -3

echo "=== all png/zlib artifacts ==="
ls /emsdk/upstream/emscripten/cache/sysroot/lib/wasm32-emscripten/ | grep -iE "png|^libz"
' 2>&1 | tail -30
