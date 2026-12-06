#!/bin/bash
set -u
IMAGE=b3d-emsdk:6.0.10-55dfeab2e8aa
W=/opt/b3dwork
MOUNTS="-v /opt/b3dcache/ports:/emsdk/upstream/emscripten/cache/ports -v $W:/w -v $W/occt/prefix-7.6.0:/occt"

docker run --rm $MOUNTS -w /w/bgui "$IMAGE" bash -c "$(cat <<'EOS'
set -u
touch build.ninja
SYS=/emsdk/upstream/emscripten/cache/sysroot/lib/wasm32-emscripten
P=/emsdk/upstream/emscripten/cache/ports
Zs=/w/cz; Ps=/w/cp; rm -rf $Zs $Ps; mkdir -p $Zs $Ps

for s in $P/zlib/zlib-1.3.2/*.c; do b=$(basename "$s" .c);
  case "$b" in example|minigzip*|zlib2ansi) continue;; esac
  emcc -O2 -pthread -matomics -mbulk-memory -I$P/zlib/zlib-1.3.2 -c "$s" -o "$Zs/$b.o" 2>/dev/null; done
for s in $P/libpng/libpng-1.6.58/*.c; do b=$(basename "$s" .c);
  case "$b" in pngtest|pngvalid|pngfix) continue;; esac
  emcc -O2 -pthread -matomics -mbulk-memory -I$P/libpng/libpng-1.6.58 -I$P/zlib/zlib-1.3.2 -c "$s" -o "$Ps/$b.o" 2>/dev/null; done
printf "#include <stdlib.h>\nvoid emscripten_longjmp(unsigned b,int v){(void)b;(void)v;abort();}\n" > /tmp/lj.c
emcc -O2 -pthread -matomics -mbulk-memory -c /tmp/lj.c -o $Ps/zzz_lj.o 2>/dev/null

rm -f $SYS/libz.a $SYS/libpng.a
/emsdk/upstream/emscripten/emar qc $SYS/libz.a $Zs/*.o; /emsdk/upstream/emscripten/emranlib $SYS/libz.a
/emsdk/upstream/emscripten/emar qc $SYS/libpng.a $Ps/*.o; /emsdk/upstream/emscripten/emranlib $SYS/libpng.a
for f in libpng libz; do for suf in -mt -mt-legacysjlj -mt-debug -mt-legacysjlj-debug -legacysjlj; do
  ln -sf $SYS/$f.a $SYS/$f$suf.a; done; done
echo "libs z=$(stat -c%s $SYS/libz.a) png=$(stat -c%s $SYS/libpng.a)"

ninja -t commands bambustudio.html 2>/dev/null | tail -1 > /w/lk.cmd
python3 - <<PY
c=open("/w/lk.cmd").read().strip()
c=c.replace("/w/ow/prefix-mt/lib/opencv4/3rdparty/liblibpng.a","")
if "-sSUPPORT_LONGJMP" not in c:
    c=c.replace("-pthread","-pthread -sSUPPORT_LONGJMP=wasm",1)
open("/w/lk2.sh","w").write(c+"\n")
PY
chmod +x /w/lk2.sh
bash /w/lk2.sh > /w/link5.log 2>&1; echo "rc=$?"
echo "--- errors ---"
grep -oE "error: [^\"]{0,100}" /w/link5.log | sed "s/error: //" | sort -u | head -6
echo "--- outputs ---"
ls -la bambustudio.wasm bambustudio.js bambustudio.html 2>/dev/null
echo "cloud syms: $(strings bambustudio.wasm 2>/dev/null | grep -c b3d_cloud)"
EOS
)" 2>&1 | tail -20